# SparkyFitness on raspberrypi5

Production tracks stable releases on fork `main`. Build and test changes on
`dev`. See the [upstream Docker Compose guide](https://codewithcj.github.io/SparkyFitness/install/docker-compose).
The overlay pins ARM64 image manifests, stores data in named volumes, and
publishes the frontend on loopback. The existing system Caddy serves
`https://sparky.fournetwork.duckdns.org` on port 443 with a public CA.
DuckDNS resolves this subdomain to the same address as `fournetwork.duckdns.org`.

## Deploy and connect

On the Pi, run from `~/SparkyFitness`. Initial setup on a replacement host
requires Docker Compose ≥2.24.4, Caddy, OpenSSL, and a public DNS name with
ports 80 and 443 routed to Caddy. If the hostname changes, update the import
site and `SPARKY_FITNESS_FRONTEND_URL` together.

```bash
bash deploy/raspberry-pi/sparky init
bash deploy/raspberry-pi/sparky deploy
sudo install -d -m 0750 -o root -g caddy /etc/caddy/sparkyfitness/enrollment
sudo install -m 0644 deploy/raspberry-pi/public.caddy /etc/caddy/sparkyfitness/site.caddy
config=/etc/caddy/Caddyfile
site='import /etc/caddy/sparkyfitness/site.caddy'
sudo grep -Fxq "$site" "$config" || printf '\n%s\n' "$site" | sudo tee -a "$config"
sudo caddy validate --adapter caddyfile --config "$config"
sudo systemctl reload caddy
```

Install the [iOS app](https://apps.apple.com/us/app/sparkyfitness/id6757314392),
enter `https://sparky.fournetwork.duckdns.org`, and sign in. Then allow the
desired Apple Health categories under **Health Sync**. The public certificate
is already trusted by iOS. Applications use SparkyFitness authentication.

The first signup becomes administrator. Normal public signup is blocked at the
edge. For first-time owner setup, use `bash deploy/raspberry-pi/enroll open`
on the Pi. Open the link in a web browser, click **Continue to SparkyFitness**,
and choose **Sign Up** within 15 minutes. Once enrolled, run
`bash deploy/raspberry-pi/enroll close` to revoke the link and disable
registration in the application. Keep the enrollment link private.

Nutrition tracking lives in the diary. Barcode lookup can use Open Food Facts.
Configure a vision-capable model for food photos in AI settings. Admins can
set up a reachable local Ollama provider or configure a cloud provider with
their own credentials. Leave private AI URLs disabled for non-admin users.
For MCP, point the client to `https://sparky.fournetwork.duckdns.org/mcp`
and use a scoped SparkyFitness API key.

## Updates and customization

```bash
bash deploy/raspberry-pi/sparky status
bash deploy/raspberry-pi/sparky update
```

The update command requires clean `main`, fetches the fork, backs up before
fast-forwarding, and applies only this Compose project. Before publishing a
release upgrade, fetch `upstream --tags`, review release notes and
migrations, merge the selected stable tag into a branch from fork `main`,
and update the version/digest pins. Run the affected package's targeted tests
and validate Compose before merging and pushing. Merge updated `main` into
`dev` and push it. Review changes to the public Caddy site separately, applying
them with the install commands and validating before a graceful reload.

For app code changes, work on `dev` and use the upstream dev Compose or run
the affected package locally. For production, build only the changed component
on a development machine with a reusable Buildx builder and
`--platform linux/arm64`. Build with repo-root context and use
`docker/Dockerfile.backend` or `docker/Dockerfile.frontend`. Publish the image
with a commit tag and pin its digest in this overlay when promoting the code.
The Pi reuses cached image layers and serves application code built elsewhere.

### Windows frontend builds

Run from a clean Windows checkout. Install Node, the pnpm version in the root
manifest, Windows OpenSSH, and tar. Publish the intended release commit to
fork `main` before deploying.

```powershell
# Build only, or reuse the verified artifact:
.\deploy\raspberry-pi\build-frontend.ps1
# Build if needed, transfer, and deploy to raspberrypi5:
.\deploy\raspberry-pi\deploy-frontend.ps1
# Run a focused test before deploying:
.\deploy\raspberry-pi\deploy-frontend.ps1 -TestPattern DailyMacroPie.test.tsx
```

Windows stores verified archives under `%LOCALAPPDATA%\SparkyFitness\frontend-builds`.
Rerun after an interrupted upload or deploy to reuse the archive. Use
`-Rebuild` to force a fresh local build. The Pi checks the archive digest and
published commit, then layers the compiled files onto the pinned ARM64 image.
It only replaces the frontend container, skips a healthy matching image, and
restores the prior settings if the replacement fails its health checks.
To revert a successful deployment, restore just the previous
`SPARKY_FRONTEND_IMAGE` value from the settings path printed by the deploy and
run `sparky deploy`. Keep backend and runtime-base changes on the release
workflow above.

## Backup and rollback

```bash
bash deploy/raspberry-pi/sparky backup
```

The backup briefly stops only the API to capture a consistent PostgreSQL dump
and uploads archive. Backups live under
`~/.local/state/sparkyfitness/backups/` with the production env and deployed
Git commit. The env contains the encryption key required by restored records.
Keep encrypted off-host copies of the backup directories.

For an image or config rollback with compatible data, redeploy from the
previous commit. For a schema rollback, use the matching pre-upgrade backup.
This replaces the app database and uploads and discards later writes.
Take a fresh backup first if the current release is usable.

```bash
archive="$HOME/.local/state/sparkyfitness/backups/<timestamp>"
git switch --detach "$(cat "$archive/commit")"
bash deploy/raspberry-pi/sparky restore "$archive" --replace
bash deploy/raspberry-pi/sparky status
```

For disaster recovery on a fresh host, install the backup's
`production.env` with mode `0600` under `~/.config/sparkyfitness/` and run
`deploy` at the recorded commit first to initialize database roles and
volumes. Use the same env when restoring on an existing host. If a restore
fails, inspect the error before bringing the API back online. Publish a
forward fix on fork `main` before resuming normal updates.
