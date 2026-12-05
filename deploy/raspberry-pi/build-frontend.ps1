[CmdletBinding()]
param(
    [string]$TestPattern,
    [switch]$Rebuild
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$frontend = Join-Path $repo 'SparkyFitnessFrontend'
$localState = Join-Path $env:LOCALAPPDATA 'SparkyFitness'
[IO.Directory]::CreateDirectory($localState) | Out-Null
$buildLock = [IO.File]::Open((Join-Path $localState 'frontend-build.lock'), 'OpenOrCreate', 'ReadWrite', 'None')

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$Command exited with code $LASTEXITCODE." }
}

Push-Location $repo
try {
    $commit = git rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve the source commit.' }
    $dirty = git status --porcelain --untracked-files=all
    if ($LASTEXITCODE -ne 0 -or $dirty) { throw 'Build from a clean, committed checkout.' }

    $pnpmVersion = (Get-Content package.json -Raw | ConvertFrom-Json).packageManager -replace '^pnpm@', ''
    $pnpm = Get-Command pnpm.cmd,pnpm -ErrorAction SilentlyContinue | Select-Object -First 1
    $cachedPnpm = Join-Path $localState "build-tools/pnpm-$pnpmVersion/package/bin/pnpm.cjs"
    $pnpmPrefix = @()
    if (Test-Path -LiteralPath $cachedPnpm) {
        $pnpmCommand = 'node'
        $pnpmPrefix = @($cachedPnpm)
    } elseif ($pnpm) {
        $pnpmCommand = $pnpm.Source
    } else {
        throw "Install pnpm $pnpmVersion with npm install --global pnpm@$pnpmVersion."
    }
    $pnpmActual = & $pnpmCommand @pnpmPrefix '--version'
    if ($LASTEXITCODE -ne 0 -or $pnpmActual -ne $pnpmVersion) {
        throw "Expected pnpm $pnpmVersion."
    }
    $nodeVersion = node --version
    if ($LASTEXITCODE -ne 0) { throw 'Cannot determine the Node.js version.' }

    $inputs = git ls-tree HEAD -- SparkyFitnessFrontend shared package.json pnpm-lock.yaml pnpm-workspace.yaml patches .npmrc
    if ($LASTEXITCODE -ne 0 -or !$inputs) { throw 'Cannot fingerprint frontend inputs.' }
    $viteInputs = @(
        Get-ChildItem Env:VITE_* | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }
        foreach ($directory in @($repo, $frontend)) {
            foreach ($name in @('.env', '.env.local', '.env.production', '.env.production.local')) {
                $file = Join-Path $directory $name
                if (Test-Path -LiteralPath $file -PathType Leaf) {
                    "$file=$((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)"
                }
            }
        }
    )
    $bytes = [Text.Encoding]::UTF8.GetBytes((@('frontend-v1', $nodeVersion, $pnpmActual, $env:NODE_ENV) + $inputs + $viteInputs) -join "`n")
    $hasher = [Security.Cryptography.SHA256]::Create()
    try { $key = [BitConverter]::ToString($hasher.ComputeHash($bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $hasher.Dispose() }

    $artifactDir = Join-Path $localState "frontend-builds/$key"
    $archive = Join-Path $artifactDir 'frontend.tar.gz'
    $checksum = Join-Path $artifactDir 'sha256.txt'
    $reuse = !$Rebuild -and (Test-Path -LiteralPath $archive) -and (Test-Path -LiteralPath $checksum) -and
        ((Get-Content -LiteralPath $checksum -Raw).Trim() -eq (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash)

    if (!$reuse -or $TestPattern) {
        Invoke-Checked $pnpmCommand ($pnpmPrefix + @('install', '--frozen-lockfile', '--filter', 'sparkyfitnessfrontend...', '--reporter=append-only'))
        if ($TestPattern) {
            Invoke-Checked $pnpmCommand ($pnpmPrefix + @('--filter', 'sparkyfitnessfrontend', 'test', '--runInBand', $TestPattern))
        }
        if (!$reuse) {
            Invoke-Checked $pnpmCommand ($pnpmPrefix + @('--filter', 'sparkyfitnessfrontend', 'run', 'typecheck'))
            Invoke-Checked $pnpmCommand ($pnpmPrefix + @('--filter', 'sparkyfitnessfrontend', 'run', 'build'))
            if ((git rev-parse HEAD) -ne $commit -or (git status --porcelain --untracked-files=all)) {
                throw 'The checkout changed during the build. Start again from a clean commit.'
            }
            foreach ($asset in @('dist/index.html', 'dist/sw.js')) {
                if (!(Test-Path -LiteralPath (Join-Path $frontend $asset) -PathType Leaf)) {
                    throw "Build output is missing $asset."
                }
            }
            [IO.Directory]::CreateDirectory($artifactDir) | Out-Null
            $pending = Join-Path $artifactDir "$([guid]::NewGuid().ToString('N')).tar.gz"
            try {
                Invoke-Checked 'tar.exe' @('-czf', $pending, '-C', $frontend, 'dist')
                Move-Item -LiteralPath $pending -Destination $archive -Force
                Set-Content -LiteralPath $checksum -Encoding Ascii -Value (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
            } finally {
                if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending }
            }
        }
    }
    if ($reuse) { Write-Host 'Using the verified Windows build already on disk.' }
    [pscustomobject]@{
        Commit = $commit.Trim()
        Archive = $archive
        Sha256 = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    }
} finally {
    Pop-Location
    $buildLock.Dispose()
}
