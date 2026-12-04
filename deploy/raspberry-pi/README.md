# SparkyFitness on raspberrypi5

Production tracks stable releases on fork `main`. Build and test changes on
`dev`. See the [upstream Docker Compose guide](https://codewithcj.github.io/SparkyFitness/install/docker-compose).
The overlay pins ARM64 image manifests, stores data in named volumes, and
publishes the frontend on loopback. A separate systemd socket binds HTTPS to
`wg0` on port 3004 and passes connections to a dedicated Caddy process.

## Deploy and connect

On the Pi, run from `~/SparkyFitness`. Initial setup on a replacement host
requires Docker Compose ≥2.24.4, Caddy ≥2.9, OpenSSL, and the existing WireGuard
address. If the WireGuard address changes, update the socket, Caddyfile, and
`SPARKY_FITNESS_FRONTEND_URL` together.

```bash
bash deploy/raspberry-pi/sparky init
bash deploy/raspberry-pi/sparky deploy
sudo install -Dm644 deploy/raspberry-pi/Caddyfile /etc/sparkyfitness/Caddyfile
sudo install -m644 deploy/raspberry-pi/sparkyfitness-https.{socket,service} /etc/systemd/system/
sudo systemctl daemon-reload
sudo ufw allow in on wg0 from 10.192.80.0/24 to 10.192.80.1 port 3004 proto tcp comment 'SparkyFitness HTTPS over WireGuard'
sudo systemctl enable --now sparkyfitness-https.socket
sudo systemctl start sparkyfitness-https.service
```

Use the private HTTPS URL `https://10.192.80.1:3004`. Export the public CA with
`sudo cat /var/lib/sparkyfitness-https/caddy/pki/authorities/local/root.crt`.
The UFW rule is needed on hosts with the Pi's default-deny inbound policy.
Transfer the public CA over SSH and install it on devices you control. On iOS, install
the downloaded profile under **Settings → General → VPN & Device Management**,
then enable trust under **Settings → General → About → Certificate Trust
Settings**. With WireGuard active, create your account in the web app before
sharing access. The first signup is the administrator. Install the
[iOS app](https://apps.apple.com/us/app/sparkyfitness/id6757314392), enter
the same HTTPS URL, sign in, and allow the desired Apple Health categories
in the app's health sync settings. The certificate authenticates this instance
and must come from the Pi or a trusted copy.

Nutrition tracking lives in the diary. Barcode lookup can use Open Food Facts.
Configure a vision-capable model for food photos in AI settings. Admins can
set up a reachable local Ollama provider or configure a cloud provider with
their own credentials. Leave private AI URLs disabled for non-admin users.
For MCP, point a client that can reach WireGuard and trust the CA to
`https://10.192.80.1:3004/mcp`, using a scoped SparkyFitness API key.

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
`dev` and push it. Review changes to the HTTPS unit separately, applying them
with the install commands and restarting only the SparkyFitness units.

For app code changes, work on `dev` and use the upstream dev Compose or run
the affected package locally. For production, build only the changed component
on a development machine with a reusable Buildx builder and
`--platform linux/arm64`. Build with repo-root context and use
`docker/Dockerfile.backend` or `docker/Dockerfile.frontend`. Publish the image
with a commit tag and pin its digest in this overlay when promoting the code.
The Pi reuses cached image layers and does not build during deployment.

## Backup and rollback

```bash
bash deploy/raspberry-pi/sparky backup
```

The backup briefly stops only the API to capture a consistent PostgreSQL dump
and uploads archive. Backups live under
`~/.local/state/sparkyfitness/backups/` with the production env and deployed
Git commit. The env contains the encryption key required by restored records.
Keep encrypted off-host copies of the backup directories and the private Caddy
state from `/var/lib/sparkyfitness-https` if preserving certificate trust.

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
