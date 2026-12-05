#!/usr/bin/env bash
set -euo pipefail
umask 077

commit=${1:-}
digest=${2:-}
upload=${3:-}
if [[ ! $commit =~ ^[a-f0-9]{40}$ || ! $digest =~ ^[a-f0-9]{64}$ || ! $upload =~ ^[a-f0-9]{32}$ ]]; then
  echo 'Usage: deploy-frontend.sh COMMIT ARCHIVE_SHA256 UPLOAD_ID' >&2
  exit 2
fi

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.."
state="${XDG_STATE_HOME:-$HOME/.local/state}/sparkyfitness"
env_file="${XDG_CONFIG_HOME:-$HOME/.config}/sparkyfitness/production.env"
artifacts="$HOME/.local/state/sparkyfitness/frontend-artifacts"
mkdir -p "$state"
exec 9>"$state/lock"
flock -n 9 || { echo 'Another SparkyFitness operation is running.' >&2; exit 1; }

compose() {
  docker compose --project-name sparkyfitness --env-file "$env_file" \
    -f docker/docker-compose.prod.yml -f deploy/raspberry-pi/compose.yml "$@"
}

test "$(git branch --show-current)" = main
test -z "$(git status --porcelain)"
git fetch origin main
if [ "$commit" != "$(git rev-parse origin/main)" ]; then
  echo 'The requested commit is no longer the published production commit.' >&2
  exit 1
fi
previous=$(cat "$state/deployed-commit")
git merge-base --is-ancestor "$previous" "$commit"
if ! git diff --quiet "$previous" "$commit" -- SparkyFitnessServer shared \
  package.json pnpm-lock.yaml pnpm-workspace.yaml patches docker/docker-compose.prod.yml \
  docker/Dockerfile.backend docker/Dockerfile.frontend docker/docker-entrypoint.sh \
  docker/nginx.conf deploy/raspberry-pi/compose.yml; then
  echo 'Backend, shared, or runtime inputs changed. Use the release deployment runbook.' >&2
  exit 1
fi

archive="$artifacts/$digest.tar.gz"
incoming="$artifacts/$upload.part"
if [ -f "$incoming" ]; then
  printf '%s  %s\n' "$digest" "$incoming" | sha256sum --check --status
  mv -f -- "$incoming" "$archive"
fi
if ! printf '%s  %s\n' "$digest" "$archive" | sha256sum --check --status; then
  echo 'The frontend archive failed its checksum. Upload it again.' >&2
  exit 1
fi

git merge --ff-only "$commit"
service=sparkyfitness-frontend
container=$(compose ps -q "$service")
test -n "$container"
base=$(SPARKY_FRONTEND_IMAGE= compose config --format json |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["services"]["sparkyfitness-frontend"]["image"])')
[[ $base == *@sha256:* ]]
base_digest=${base##*@sha256:}
image="sparkyfitness-frontend:${digest}-${base_digest:0:12}"

verify() {
  curl -fsS --max-time 10 http://127.0.0.1:13004/ >/dev/null &&
    curl -fsS --max-time 10 http://127.0.0.1:13004/sw.js >/dev/null &&
    curl -fsS --max-time 10 http://127.0.0.1:13004/api/health/ready >/dev/null
}

if [ "$(docker inspect --format '{{.Config.Image}}' "$container")" = "$image" ]; then
  verify
  printf '%s\n' "$commit" > "$state/deployed-commit"
  echo 'The verified frontend is already running. No restart needed.'
  exit 0
fi

if ! docker image inspect "$image" >/dev/null 2>&1; then
  stage=$(mktemp -d "$state/frontend-assets.XXXXXXXX")
  trap 'rm -rf -- "$stage"' EXIT
  tar -xzf "$archive" -C "$stage"
  test -s "$stage/dist/index.html"
  test -s "$stage/dist/sw.js"
  docker buildx build --load --platform linux/arm64 --build-arg "BASE_IMAGE=$base" \
    --label "org.opencontainers.image.revision=$commit" -t "$image" \
    -f deploy/raspberry-pi/Dockerfile.frontend-assets "$stage"
  docker run --rm --user nginx --entrypoint /bin/sh "$image" -ec \
    'test -r /usr/share/nginx/html/index.html && test -r /usr/share/nginx/html/sw.js'
fi

previous_env=$(mktemp "$state/frontend-previous.XXXXXXXX")
cp "$env_file" "$previous_env"
pending_env=$(mktemp "$env_file.XXXXXXXX")
sed '/^SPARKY_FRONTEND_IMAGE=/d' "$env_file" > "$pending_env"
printf 'SPARKY_FRONTEND_IMAGE=%s\n' "$image" >> "$pending_env"
mv -T "$pending_env" "$env_file"

activate() {
  compose up -d --no-deps --no-build --pull never --wait --wait-timeout 90 "$service"
}

if ! activate || ! verify; then
  echo 'Frontend health check failed. Restoring the previous image.' >&2
  install -m 0600 "$previous_env" "$env_file"
  activate && verify || echo 'Rollback did not pass its health check.' >&2
  exit 1
fi
printf '%s\n' "$commit" > "$state/deployed-commit"
echo "SparkyFitness frontend healthy at $commit. Previous settings: $previous_env"
