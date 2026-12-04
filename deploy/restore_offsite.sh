#!/bin/sh
set -eu
umask 077

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

[ "$#" -eq 2 ] || fail 'usage: restore_offsite.sh prepare|export|install /absolute/workspace'
action=$1
work=$2
case "$work" in
  /*) ;;
  *) fail 'use an absolute recovery workspace path' ;;
esac

repo_dir=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
env_file=${ENV_FILE:-$repo_dir/.env.production}
# shellcheck source=deploy/detect_target.sh
. "$repo_dir/deploy/detect_target.sh"

compose() {
  if [ "$target" = shared-host ]; then
    set -- -f "$repo_dir/docker/docker-compose.shared-host.yml" "$@"
  fi
  docker compose --env-file "$env_file" -f "$repo_dir/docker/docker-compose.production.yml" "$@"
}

case "$action" in
  prepare|install)
    : "${BACKEND_IMAGE:?set BACKEND_IMAGE to the tested local image}"
    export BACKEND_IMAGE
    [ -r "$env_file" ] || fail 'the production Compose environment file must be readable'
    target=${DEPLOYMENT_TARGET:-$(detect_target)}
    case "$target" in
      dedicated|shared-host) ;;
      *) fail 'DEPLOYMENT_TARGET must be dedicated or shared-host' ;;
    esac
    ;;
  export) ;;
  *) fail 'usage: restore_offsite.sh prepare|export|install /absolute/workspace' ;;
esac

if [ "$action" = prepare ]; then
  : "${BACKUP_S3_ENDPOINT:?set BACKUP_S3_ENDPOINT}"
  : "${BACKUP_S3_REGION:?set BACKUP_S3_REGION}"
  : "${BACKUP_S3_BUCKET:?set BACKUP_S3_BUCKET}"
  : "${CLAVIS_RESTORE_KEY:?set CLAVIS_RESTORE_KEY}"
  : "${CLAVIS_AGE_IDENTITY_FILE:?set CLAVIS_AGE_IDENTITY_FILE}"
  [ -r "$CLAVIS_AGE_IDENTITY_FILE" ] || fail 'the age identity file must be readable'
  mkdir -m 700 "$work"
else
  [ -f "$work/restored.sqlite3" ] || fail 'prepare a verified restore workspace first'
fi

scratch=$(mktemp -d "$work/.restore.XXXXXX")
trap 'rm -rf "$scratch"' 0
trap 'exit 130' INT
trap 'exit 143' TERM

case "$action" in
  prepare)
    aws --endpoint-url "$BACKUP_S3_ENDPOINT" --region "$BACKUP_S3_REGION" \
      --output json --no-cli-pager s3api get-object --bucket "$BACKUP_S3_BUCKET" \
      --key "$CLAVIS_RESTORE_KEY" "$scratch/backup.age" \
      > "$scratch/metadata.json" 2> "$scratch/aws.stderr" || {
      python3 - "$repo_dir/backend/app/infrastructure/store/offsite_backup.py" \
        "$scratch/aws.stderr" >&2 <<'PY'
import runpy
import sys
from pathlib import Path

stderr_tail = runpy.run_path(sys.argv[1])['stderr_tail']
tail = stderr_tail(Path(sys.argv[2]).read_bytes(), None)
print(': '.join(filter(None, ['Clavis backup download failed', tail])))
PY
      exit 1
    }
    python3 - "$scratch/metadata.json" "$scratch/backup.age" <<'PY'
import hashlib
import json
import sys
from pathlib import Path

metadata = json.loads(Path(sys.argv[1]).read_text())
encrypted = Path(sys.argv[2])
with encrypted.open('rb') as file:
    checksum = hashlib.file_digest(file, 'sha256').hexdigest()
if (encrypted.stat().st_size != metadata.get('ContentLength')
        or checksum != (metadata.get('Metadata') or {}).get('sha256')):
    raise SystemExit('Clavis backup size or checksum mismatch')
PY
    age --decrypt --identity "$CLAVIS_AGE_IDENTITY_FILE" \
      --output "$scratch/restored.sqlite3" "$scratch/backup.age"
    python3 - "$scratch/restored.sqlite3" <<'PY'
import sqlite3
import sys
from contextlib import closing
from pathlib import Path

source = Path(sys.argv[1]).as_uri() + '?mode=ro&immutable=1'
with closing(sqlite3.connect(source, uri=True)) as restored:
    if restored.execute('PRAGMA integrity_check').fetchall() != [('ok',)]:
        raise SystemExit('Clavis restore integrity check failed')
PY
    mv "$scratch/restored.sqlite3" "$work/restored.sqlite3"
    compose stop clavis-backup clavis-api
    if [ "${CLAVIS_SKIP_SAFETY_BACKUP:-0}" != 1 ]; then
      compose run --rm --no-deps -T --pull never --entrypoint sh clavis-backup -ec "$(cat <<'SH'
.venv/bin/python -m app.infrastructure.store.backup --directory /backups/pre-deploy \
  --keep "$BACKUP_KEEP" --if-exists
SH
      )"
    fi
    ;;
  export)
    : "${NUMER_FUNCTIONS_DIR:?set NUMER_FUNCTIONS_DIR to the NUmer functions directory}"
    : "${GCLOUD_PROJECT:?set GCLOUD_PROJECT}"
    : "${CLAVIS_ACCOUNT_EVENT_ISSUER:?set CLAVIS_ACCOUNT_EVENT_ISSUER}"
    (
      cd "$NUMER_FUNCTIONS_DIR"
      node > "$scratch/numer-deletions.json" <<'JS'
const admin = require('firebase-admin');

async function exportDeletions() {
  const { GCLOUD_PROJECT, CLAVIS_ACCOUNT_EVENT_ISSUER } = process.env;
  admin.initializeApp({ projectId: GCLOUD_PROJECT });
  const events = await admin.firestore().collection('accountEvents')
    .where('type', '==', 'account.deleted').get();
  const ids = events.docs.filter(event => event.get('issuer') === CLAVIS_ACCOUNT_EVENT_ISSUER)
    .map(event => event.id);
  process.stdout.write(JSON.stringify(ids));
}

exportDeletions().catch(() => {
  console.error('Clavis deletion export failed');
  process.exitCode = 1;
});
JS
    )
    python3 - "$scratch/numer-deletions.json" "${CLAVIS_PRE_RESTORE_DB:-}" \
      > "$scratch/deletions.json" <<'PY'
import json
import sqlite3
import sys
from contextlib import closing
from pathlib import Path

ids = set(json.loads(Path(sys.argv[1]).read_text()))
if sys.argv[2]:
    source = Path(sys.argv[2]).resolve().as_uri() + '?mode=ro&immutable=1'
    with closing(sqlite3.connect(source, uri=True)) as db:
        ids.update(event_id for (event_id,) in db.execute(
            "SELECT id FROM processed_account_events WHERE substr(id, 1, 8) = 'deleted_'"
        ))
json.dump(sorted(ids), sys.stdout)
PY
    mv "$scratch/deletions.json" "$work/deletions.json"
    ;;
  install)
    [ -f "$work/deletions.json" ] || fail 'export and review deletion IDs before installing'
    tar -cf "$scratch/restore.tar" -C "$work" restored.sqlite3 deletions.json
    compose stop clavis-backup clavis-api
    compose run --rm --no-deps -T --pull never --entrypoint sh clavis-backup -ec "$(cat <<'SH'
set -u
umask 077
data_dir=$1
scratch=$(mktemp -d "$data_dir/.restore.XXXXXX")
trap 'rm -rf "$scratch"' 0
trap 'exit 130' INT
trap 'exit 143' TERM
tar -xf - -C "$scratch"
.venv/bin/python -m app.infrastructure.store.replay_account_deletions \
  --database "$scratch/restored.sqlite3" < "$scratch/deletions.json"
.venv/bin/python - "$scratch/restored.sqlite3" "$data_dir/clavis.sqlite3" <<'PY'
import sqlite3
import sys
from contextlib import closing
from pathlib import Path

source = Path(sys.argv[1]).as_uri() + "?mode=ro"
with closing(sqlite3.connect(source, uri=True)) as restored:
    if restored.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
        raise SystemExit("Clavis restore integrity check failed")
    with closing(sqlite3.connect(sys.argv[2])) as live:
        restored.backup(live)
PY
SH
    )" restore /data < "$scratch/restore.tar"
    compose up -d --wait --pull never clavis-api clavis-backup
    ;;
esac
