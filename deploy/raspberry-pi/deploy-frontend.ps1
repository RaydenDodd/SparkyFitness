[CmdletBinding()]
param(
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9.-]*$')]
    [string]$SshHost = 'raspberrypi5',
    [string]$TestPattern,
    [switch]$Rebuild
)

$ErrorActionPreference = 'Stop'
Push-Location (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
try {
    git fetch origin main
    if ($LASTEXITCODE -ne 0) { throw 'Could not check the production branch.' }
    $published = (git rev-parse origin/main).Trim()
    if ($LASTEXITCODE -ne 0 -or $published -ne (git rev-parse HEAD).Trim()) {
        throw 'Deploy from the exact commit published on origin/main.'
    }

    $build = & (Join-Path $PSScriptRoot 'build-frontend.ps1') -TestPattern $TestPattern -Rebuild:$Rebuild
    if ($build.Commit -ne $published) { throw 'The source commit changed during the build.' }
    $uploadId = [guid]::NewGuid().ToString('N')
    $remoteDir = '.local/state/sparkyfitness/frontend-artifacts'
    $remoteArchive = "$remoteDir/$($build.Sha256).tar.gz"
    $pending = "$remoteDir/$uploadId.part"
    ssh $SshHost "umask 077; mkdir -p $remoteDir && printf '%s  %s\n' $($build.Sha256) $remoteArchive | sha256sum --check --status"
    switch ($LASTEXITCODE) {
        0 { Write-Host 'The verified archive is already on the Pi. Skipping the upload.' }
        1 {
            scp $build.Archive "${SshHost}:$pending"
            if ($LASTEXITCODE -ne 0) { throw 'Upload failed. Rerun to reuse the Windows build.' }
        }
        default { throw 'Could not reach the Pi over SSH.' }
    }
    ssh $SshHost "cd ~/SparkyFitness && bash deploy/raspberry-pi/deploy-frontend.sh $($build.Commit) $($build.Sha256) $uploadId"
    if ($LASTEXITCODE -ne 0) { throw 'The Pi did not complete the frontend deployment.' }
} finally {
    Pop-Location
}
