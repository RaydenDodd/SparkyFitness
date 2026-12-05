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

For a web-only build without a registry, run the frontend build on your
development machine. Transfer its `dist/` directory to the Pi outside the
checkout. Package those static files using the upstream frontend's pinned image
as the base:

```bash
base_image='<upstream frontend image with digest from compose.yml>'
asset_dir='<directory containing dist/>'
image="sparkyfitness-frontend:$(git rev-parse --short HEAD)"
docker buildx build --load --platform linux/arm64 \
  --build-arg "BASE_IMAGE=$base_image" \
  -f deploy/raspberry-pi/Dockerfile.frontend-assets -t "$image" "$asset_dir"
```

Set `SPARKY_FRONTEND_IMAGE` to that tag in the Pi's `production.env` and run
`sparky deploy`. Set the previous tag back to roll back the frontend, or remove
the override to use the upstream pin. Rebuild the custom image when changing
its base release. This packaging step runs only a small image build on the Pi.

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
