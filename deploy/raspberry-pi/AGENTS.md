# Raspberry Pi deployment

The upstream React/Nginx frontend proxies to the Express server. PostgreSQL and
uploads use project-scoped named volumes. The DB and server have no published
ports. Docker publishes the frontend only on loopback. The independent Caddy
service inherits its HTTPS socket from systemd, which binds it to `wg0`.

Run `bash deploy/raspberry-pi/sparky status` for readiness, `backup` before
upgrades, and `update` from the Pi's clean main checkout. See [the runbook](README.md)
for installation, test builds, and rollback. Keep production on release pins and
develop on dev. Run targeted checks in the component you touch. Store configs
with secrets, TLS keys, personal data, and backups outside the repository. Use
only the SparkyFitness Compose project. Leave unrelated services and shared host
configuration alone.
