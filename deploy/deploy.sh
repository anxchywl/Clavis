#!/bin/sh
set -eu

repo_dir=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
env_file=${ENV_FILE:-$repo_dir/.env.production}
deploy_ref=${DEPLOY_REF:-$(git -C "$repo_dir" rev-parse --verify HEAD)}
image="clavis-backend:$deploy_ref"

# a host already running another project's caddy on 80/443 fronts clavis
# through that proxy instead of publishing a port of its own
target=${DEPLOYMENT_TARGET:-}
if [ -z "$target" ]; then
  if docker ps --format '{{.Names}}' | grep -qx wished-caddy; then
    target=shared-host
  else
    target=dedicated
  fi
fi
compose() {
  if [ "$target" = "shared-host" ]; then
    set -- -f "$repo_dir/docker/docker-compose.shared-host.yml" "$@"
  fi
  docker compose --env-file "$env_file" -f "$repo_dir/docker/docker-compose.production.yml" "$@"
}

DEPLOYMENT_TARGET=$target ENV_FILE=$env_file "$repo_dir/deploy/preflight.sh"

# another project on this host logs docker in to ghcr.io with a token that
# expires, and a stale login fails even anonymous pulls of public images, so
# the build reads no shared registry credentials at all
build_config=$(mktemp -d)
if ! DOCKER_CONFIG=$build_config docker build --pull --tag "$image" \
  --file "$repo_dir/backend/Dockerfile" "$repo_dir"; then
  rm -rf "$build_config"
  exit 1
fi
rm -rf "$build_config"

previous_container=$(compose ps -q clavis-api)
previous_image=
if [ -n "$previous_container" ]; then
  previous_image=$(docker inspect --format '{{.Config.Image}}' "$previous_container")
  previous_schema=$(docker run --rm --network none --entrypoint .venv/bin/python \
    "$previous_image" -c '
from app.config import AuthAdapter
from app.infrastructure.store.sqlite import SCHEMA_VERSION

print(SCHEMA_VERSION if hasattr(AuthAdapter, "firebase") else "no-firebase")
')
  case "$previous_schema" in
    no-firebase) ;;
    ''|*[!0-9]*) echo "could not determine previous SQLite schema version" >&2; exit 1 ;;
  esac
fi

backup_keep=$(sed -n 's/^BACKUP_KEEP=//p' "$env_file" | head -1)
set -- --directory /backups/pre-deploy --offsite pre-deploy \
  --keep "${BACKUP_KEEP:-${backup_keep:-14}}"
if [ -z "$previous_image" ]; then
  set -- "$@" --if-exists
fi
BACKEND_IMAGE=$image compose run --rm --no-deps -T --entrypoint .venv/bin/python \
  clavis-backup -m app.infrastructure.store.backup "$@"

reset_schema() {
  BACKEND_IMAGE=$image compose run --rm --no-deps -T --entrypoint .venv/bin/python \
    clavis-backup -c '
import sqlite3
import sys
from contextlib import closing

path, target = sys.argv[1], int(sys.argv[2])
with closing(sqlite3.connect(f"file:{path}?mode=rw", uri=True)) as db, db:
    db.execute("BEGIN IMMEDIATE")
    version = db.execute("PRAGMA user_version").fetchone()[0]
    if (version, target) == (2, 1):
        db.execute("PRAGMA user_version = 1")
    elif version > target:
        raise SystemExit(f"unsupported SQLite downgrade: {version} to {target}")
' /data/clavis.sqlite3 "$previous_schema"
}

rollback() {
  status=$?
  trap - EXIT
  trap '' INT TERM
  if [ "$status" -eq 0 ] || [ -z "$previous_image" ]; then
    exit "$status"
  fi

  if ! BACKEND_IMAGE=$image compose stop clavis-api; then
    echo "automatic rollback failed to stop the backend. Inspect the pre-deploy backup before recovery" >&2
  elif [ "$previous_schema" = "no-firebase" ]; then
    echo "automatic rollback skipped because the previous backend image does not support Firebase" >&2
  else
    echo "deployment failed; restoring previous backend image" >&2
    if ! reset_schema ||
      ! BACKEND_IMAGE=$previous_image compose up -d --no-deps clavis-api; then
      echo "automatic rollback failed; inspect the pre-deploy backup before recovery" >&2
    fi
  fi
  exit "$status"
}
trap rollback EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

BACKEND_IMAGE=$image compose up -d --remove-orphans

attempt=0
until curl --fail --silent --show-error --max-time 8 \
  "https://$(sed -n 's/^CLAVIS_API_DOMAIN=//p' "$env_file" | head -1)/health/ready" >/dev/null; do
  attempt=$((attempt + 1))
  [ "$attempt" -lt 30 ] || exit 1
  sleep 2
done

trap - EXIT INT TERM
echo "deployment completed: $deploy_ref"
