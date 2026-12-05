# Raspberry Pi deployment

The upstream React/Nginx frontend proxies to the Express server. PostgreSQL and
uploads use project-scoped named volumes. The DB and server have no published
ports. Docker publishes the frontend only on loopback. The shared host Caddy
routes the dedicated DuckDNS hostname to this frontend over the existing
public HTTPS listener. Retain the SparkyFitness signup restriction and keep
temporary owner enrollment credentials outside Git.

Run `bash deploy/raspberry-pi/sparky status` for readiness, `backup` before
upgrades, and `update` from the Pi's clean main checkout. See [the runbook](README.md)
for installation, test builds, and rollback. Keep production on release pins and
develop on dev. For frontend-only releases, use `deploy-frontend.ps1` on Windows
to reuse or build the frontend and deploy only that container. Run targeted
checks in the component you touch. Store configs
with secrets, TLS keys, personal data, and backups outside the repository. Use
only the SparkyFitness Compose project. Keep Caddy edits scoped to the
SparkyFitness import and validate before reloading the shared service.
