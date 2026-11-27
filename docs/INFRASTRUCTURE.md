# Development and verification

This repository was tested with Flutter 3.38.5, Dart 3.10.4, Python 3.12, and `uv` 0.11. The sample mode needs no service or credential.

## Run the demo on sample data

```sh
cd piano_room_feature
flutter pub get
flutter gen-l10n
cd ../piano_room_app
flutter pub get
flutter run -d chrome
```

Standalone access works only in debug mode. Set `ENABLE_DEV_ACCESS=false` to close it in debug. Profile and release builds always show the localized closed screen.

Use `PIANO_LOCALE=en`, `ru`, or `kk` to set the language. Without it, the app uses the device locale and falls back to English.

Use `PIANO_SCENARIO` with one of these values:

`normal`, `offline`, `conflict`, `penalty`, `empty`, `closed`, `upcoming`, `dropped`, `noShow`

Unknown values fail instead of loading a default fixture. The demo runs at a fixed time, and its data resets on restart.

## Run against the backend

Copy `.env.example` to an untracked .env file at the repository root, and set `DEVELOPMENT_AUTH_TOKEN` and `DEVELOPMENT_OPERATOR_AUTH_TOKEN` to two different random values. Set `DEVELOPMENT_CLOCK=2026-09-20T21:15:00+05:00` to simulate the Sunday booking window on any day.

```sh
uv sync --project backend --extra dev
uv run --project backend uvicorn app.main:create_app --factory --app-dir backend --reload --port 8000
```

Set `LOCAL_PIANO_API_URL` to the URL of your local backend and export the same disposable student token as `DEVELOPMENT_AUTH_TOKEN`. Then run the debug demo:

```sh
cd piano_room_app
flutter run \
  --dart-define=PIANO_BACKEND=remote \
  --dart-define=PIANO_API_BASE_URL="$LOCAL_PIANO_API_URL" \
  --dart-define=PIANO_ACCESS_TOKEN="$DEVELOPMENT_AUTH_TOKEN" \
  --dart-define=PIANO_STUDENT_ID=student-a
```

Plain HTTP is allowed only for local development hosts in a debug build. A malformed
URL or missing token or student id shows the localized misconfiguration screen.
Pass the local URL explicitly because an omitted URL selects the app's built-in
backend default. Use only disposable local tokens in this demo.

`docker compose --env-file .env -f docker/docker-compose.yml up --build` runs the same service in a container, with the database on a named volume.

## Production sign-in

Open Piano Room inside NUmer and sign in with a verified campus email.

## Settings

The service reads its settings from the environment. `.env.example` lists them with comments. The main rules:

- `APP_ENV` defaults to `production`, which refuses `DEVELOPMENT_CLOCK`, API docs, and plain HTTP origins. Wildcard CORS is refused in every environment.
- Set `AUTH_ADAPTER` explicitly. Production requires `firebase`, `FIREBASE_PROJECT_ID`, and `ACCOUNT_EVENTS_SECRET` for [account events](#account-events). [API.md](API.md) describes the adapters, campus email domain, and role settings.
- `DATABASE_PATH` points at one SQLite file. In the container it is clavis.sqlite3 on the data volume.
- `/health/live` answers if the process is up. `/health/ready` also checks the database.

## Identity library

`numer-identity` is a git dependency from the public NUmer repository, pinned by tag and locked to a commit in `backend/uv.lock`. `uv sync` therefore needs `git` and access to GitHub. The image installs `git` in its builder stage only; the runtime stage copies the virtual environment and carries no `git`.

## Switching to Firebase sign-in

The database keys students on a bare subject, so rows written under host student ids do not belong to anyone once the subject is a Firebase uid. Count them first. This opens the database read-only and prints three numbers, never a subject: distinct subjects in `bookings`, how many look like a Firebase uid (28 letters or digits), and how many do not.

```sh
docker exec clavis-api .venv/bin/python -m app.commands.list_subjects
```

An image built before the command existed can run it from a checkout, on the host:

```sh
docker exec -i clavis-api .venv/bin/python - < backend/app/commands/list_subjects.py
```

Locally, run `uv run python -m app.commands.list_subjects` in `backend/` with `DATABASE_PATH` pointing at the database.

Then set `AUTH_ADAPTER=firebase`, `FIREBASE_PROJECT_ID` and `ACCOUNT_EVENTS_SECRET` in the production environment file and deploy. The Firebase adapter accepts Firebase ID tokens in place of legacy host tokens.

## Account events

NUmer calls `POST /internal/v1/account-events` when an account is deleted. The endpoint takes no user token and is left out of the API description. It requires a body signed in `X-Numer-Signature` with `ACCOUNT_EVENTS_SECRET`, at most five minutes from server time. A handled event gets 204, a missing or wrong signature gets 401, and an unset secret gets 503. NUmer retries non-2xx responses for up to 72 hours and alerts on delivery failure.

`account.deleted` for the issuer of `FIREBASE_PROJECT_ID` releases the student's confirmed bookings whose start is at or after server time, deletes their remembered requests and weekly limit, and replaces their subject on every booking with `deleted-account`. The cleanup and the processed event record share one transaction. An `account.disabled` event is acknowledged and recorded without changing booking data.

Authenticated requests look up `deleted_<uid>` by event id and return 401 if the deletion was processed, even while the token still verifies. Booking creation checks inside its write transaction so it cannot recreate a booking under a deleted UID. A deletion for another issuer returns 503, logs a warning containing only the event id, and leaves the event queued in NUmer for retry.

The store keeps the booking rows under `deleted-account`, including their slots and past attendance, and updates their modification timestamps. It records handled event ids and times so retries are harmless. Backups taken before a deletion still hold the subject until rotation. Follow the [account deletion replay](#replay-account-deletions) before reopening a restored database.

## CI and deployment

CI runs on pushes to `main` and on pull requests. Change filters gate the backend, Flutter, and deployment jobs. CI checks the backend (format, lint, types, bandit, tests with a 90 percent floor) and the Flutter packages (format, analyze, tests, 85 percent feature floor). It also builds a debug APK and shellchecks the deploy scripts. It validates both production compose shapes, builds the image, and scans the full history with gitleaks and the backend and standalone app lockfiles with osv-scanner. Actions are pinned to commit SHAs. `backend/tests/unit/test_ci_policy.py` fails the build if a pin, a permission block, a scan, or a deployment guard is removed.

A tag matching `v*.*.*` deploys. `Deploy` stops before touching anything if a secret is missing or CI has not passed on that exact commit. It connects over SSH with a pinned host key and runs `deploy/deploy.sh` in the checkout on the host. Then it checks `/health/ready` from outside. The owner can run the workflow with an older tested commit that supports Firebase and the live database schema.

| Name | Kind, in the `production` environment | Value |
|---|---|---|
| `SSH_HOST` | secret | the shared host |
| `SSH_USER` | secret | `deploy`, which owns the checkout and may run docker |
| `SSH_PRIVATE_KEY` | secret | a key used only by this repository's workflow |
| `SSH_KNOWN_HOSTS` | secret | `ssh-keyscan` output for the host |
| `DEPLOY_PATH` | secret | checkout path on the server |
| `CLAVIS_API_DOMAIN` | variable | deployment domain |

`deploy/deploy.sh` runs `deploy/preflight.sh`, builds the image for the commit, takes a pre-deploy backup, starts the release, and waits for `/health/ready` over HTTPS. Preflight checks the Firebase production settings, the clean checkout, and ownership of the backup directory. It also rejects development tokens, a development clock, and enabled API docs.

Copy `deploy/production.env.example` to `.env.production` at the checkout root and limit access to the deploy user. Fill in the Firebase project id and account events secret before deploying.

In shared-host mode, Clavis joins the existing reverse proxy network and publishes no port. The Wished repository owns the proxy configuration.

The API container runs as uid 10001 on a read-only root file system. The data volume is its only persistent writable mount. A temporary file system is also mounted for scratch files. `clavis-backup` takes an online SQLite snapshot once a day into the host backup directory and keeps the newest `BACKUP_KEEP` copies.

Before Compose replaces the API, the deploy script uses SQLite's online backup API. It writes an integrity-checked copy to `/var/backups/clavis/pre-deploy` and keeps the newest `BACKUP_KEEP` copies in that directory. A failed backup aborts the deployment. A first deployment with an empty volume skips the copy.

Automatic rollback reuses the production environment file, so the previous API image must support Firebase and its container must have been running before deployment. The script checks Firebase support in the image itself. If startup or readiness fails during the upgrade from a host-only image such as v0.1.x, the script stops the failed release and leaves the live schema and pre-deploy backup available for recovery. Recover with a tested Firebase image that supports the live schema.

For a Firebase-capable previous image, rollback stops the API and checks the live database against that image's schema version. It resets `PRAGMA user_version` from 2 to 1 before starting a schema 1 image. Schema 2 only added the handled account events table, so the table and any writes made since the backup stay in the live database. A database already supported by the previous image needs no version change. For any other downgrade, rollback stops with an error and leaves the pre-deploy copy available for recovery.

The service is one process with one connection. A second replica needs a shared database first.

## Off-site backups

After each verified daily or pre-deploy SQLite snapshot, Clavis encrypts the file with `age` and sends it to the private S3 bucket under `clavis/daily/` or `clavis/pre-deploy/`. It stores the ciphertext's SHA-256 as object metadata and downloads the object to compare its byte count and checksum. After verification, it deletes snapshot objects in those two prefixes whose UTC filename timestamp is older than `BACKUP_REMOTE_RETENTION_DAYS`. The daily job prunes both prefixes.

An off-site error emits `BACKUP OFFSITE FAILED` with the failed step. The local copy and its rotation have already finished. A local failure still fails the backup command and aborts a pre-deploy backup. A successful off-site run emits `BACKUP OFFSITE OK` with the object key. The daily job updates `/var/backups/clavis/offsite/verified` only after the upload, readback and retention succeed.

### Owner setup

1. Create a private S3-compatible bucket on storage independent of the Clavis host. Scope the backup credentials to list the `clavis/` prefix and put, get and delete objects under `clavis/daily/` and `clavis/pre-deploy/`. If the bucket versions objects, configure expiration of noncurrent versions and delete markers so old copies also expire. Allow outbound HTTPS from the backup container to the storage endpoint.
2. Generate an `age` identity and keep its private key in a recovery location independent of the host. Keep old identities until the backups encrypted to them expire. Set these values in `.env.production` from [the example](../deploy/production.env.example).

   | Variable | Owner value |
   |---|---|
   | `BACKUP_AGE_RECIPIENT` | Public `age` recipient |
   | `BACKUP_S3_ENDPOINT` | HTTPS S3 endpoint |
   | `BACKUP_S3_REGION` | S3 signing region |
   | `BACKUP_S3_BUCKET` | Private backup bucket |
   | `BACKUP_S3_ACCESS_KEY_ID`, `BACKUP_S3_SECRET_ACCESS_KEY` | Scoped backup credentials |
   | `BACKUP_REMOTE_RETENTION_DAYS` | Positive whole days, default `30` |
   | `BACKUP_KEEP` | Existing local copies per directory, default `14` |

3. Bind-mount `/var/backups/clavis/offsite` read-only in the NUmer monitor and add `clavis-offsite|<monitor mount path>|26` to its `BACKUPS` setting. Create the host directory with owner uid 10001 if the daily job has yet to create it. The `BACKUP STALE clavis-offsite` alert tracks the last successful daily off-site run. If you collect container and deploy logs, alert on `BACKUP OFFSITE FAILED` for immediate failures. Check for a fresh verification marker and run a staging restore from the remote copy after configuring storage.

### Download, verify and decrypt

Run the recovery steps in the same shell on a trusted machine with AWS CLI v2, `age`, Python 3 and `sqlite3`. Set `BACKUP_S3_ENDPOINT`, `BACKUP_S3_REGION` and `BACKUP_S3_BUCKET` from the recovery configuration. Use read-only AWS credentials for the backup prefixes. Set `CLAVIS_RESTORE_KEY` to the selected object's key and `CLAVIS_AGE_IDENTITY_FILE` to the matching private identity file. Prefer the most recent usable snapshot. The key timestamp is UTC.

```sh
set -eu
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

aws --endpoint-url "$BACKUP_S3_ENDPOINT" --region "$BACKUP_S3_REGION" \
  --output json --no-cli-pager s3api get-object --bucket "$BACKUP_S3_BUCKET" \
  --key "$CLAVIS_RESTORE_KEY" "$work/backup.age" > "$work/metadata.json" 2>/dev/null || {
  echo "Clavis backup download failed" >&2
  exit 1
}
python3 - "$work/metadata.json" "$work/backup.age" <<'PY'
import hashlib
import json
import sys
from pathlib import Path

metadata = json.loads(Path(sys.argv[1]).read_text())
encrypted = Path(sys.argv[2])
with encrypted.open('rb') as file:
    checksum = hashlib.sha256()
    for block in iter(lambda: file.read(1024 * 1024), b''):
        checksum.update(block)
if (encrypted.stat().st_size != metadata['ContentLength']
        or checksum.hexdigest() != metadata['Metadata']['sha256']):
    raise SystemExit('Clavis backup size or checksum mismatch')
PY
age --decrypt --identity "$CLAVIS_AGE_IDENTITY_FILE" \
  --output "$work/restored.sqlite3" "$work/backup.age"
test "$(sqlite3 -readonly "file:$work/restored.sqlite3?immutable=1" 'PRAGMA integrity_check;')" = ok
```

### Replay account deletions

From the Clavis checkout on the destination, use a tested `BACKEND_IMAGE` available to the Docker engine. Set `DEPLOYMENT_TARGET=shared-host` for a shared-host deployment. Stop the API and daily backup before collecting deletion ids. If the current database is readable, preserve a safety copy and set `CLAVIS_PRE_RESTORE_DB` to its path. If the Docker engine is on a different machine from the recovery workspace, transfer the verified database securely before installing it.

```sh
clavis_checkout=$PWD
compose() {
  if [ "${DEPLOYMENT_TARGET:-dedicated}" = shared-host ]; then
    set -- -f "$clavis_checkout/docker/docker-compose.shared-host.yml" "$@"
  fi
  docker compose --env-file "$clavis_checkout/.env.production" \
    -f "$clavis_checkout/docker/docker-compose.production.yml" "$@"
}
compose stop clavis-backup clavis-api
```

If a readable live database is available, take the safety copy now.

```sh
compose run --rm --no-deps -T --entrypoint sh clavis-backup -ec '
  .venv/bin/python -m app.infrastructure.store.backup --directory /backups/pre-deploy \
    --keep "$BACKUP_KEEP" --offsite pre-deploy
'
```

Replay every deletion for this Firebase issuer newer than the snapshot, including deletions Clavis had already acknowledged. Also include older events absent from the snapshot's `processed_account_events` table. Replaying ids already present is safe. The replay runs the normal Clavis deletion cleanup and records each id in the same transaction. Importing processed ids alone would leave restored bookings and other account data under those subjects.

From NUmer's `functions` directory, use the owner's authorized Firebase Admin credentials. Set `GCLOUD_PROJECT` to the NUmer project holding `accountEvents` and `CLAVIS_ACCOUNT_EVENT_ISSUER` to the exact issuer for Clavis's configured Firebase project. Export all retained deletion ids for that issuer, without filtering on delivery status.

```sh
node > "$work/deletions.json" <<'JS'
const admin = require('firebase-admin');

async function exportDeletions() {
  const { GCLOUD_PROJECT, CLAVIS_ACCOUNT_EVENT_ISSUER } = process.env;
  if (!GCLOUD_PROJECT || !CLAVIS_ACCOUNT_EVENT_ISSUER) throw new Error();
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
```

If a database copy from immediately before recovery is available, also export its processed deletion ids. This covers deletions whose NUmer events have expired. Set `CLAVIS_PRE_RESTORE_DB` to that verified copy.

```sh
sqlite3 -readonly "file:$CLAVIS_PRE_RESTORE_DB?immutable=1" \
  "SELECT json_group_array(id) FROM processed_account_events WHERE substr(id, 1, 8) = 'deleted_';" \
  > "$work/processed-deletions.json"
```

Run the replay from the Clavis checkout for each available export.

```sh
uv run --directory backend --frozen python -m app.infrastructure.store.replay_account_deletions \
  --database "$work/restored.sqlite3" < "$work/deletions.json"
if [ -f "$work/processed-deletions.json" ]; then
  uv run --directory backend --frozen python -m app.infrastructure.store.replay_account_deletions \
    --database "$work/restored.sqlite3" < "$work/processed-deletions.json"
fi
```

NUmer retains fully delivered events for 90 days. If the available exports leave a gap after the snapshot, keep Clavis offline until the missing deletions have been recovered. NUmer's `functions/scripts/requeue_account_events.js --id <event-id> --apply` can retry failed deliveries when the handler is reachable. Previously acknowledged deliveries must be covered by the export and offline replay.

### Restore and reopen

Keep both services stopped until the replayed database is installed. The command checks SQLite integrity again before copying into the live volume.

```sh
compose run --rm --no-deps -T --entrypoint sh clavis-backup -ec '
  umask 077
  scratch=$(mktemp -d /data/.restore.XXXXXX)
  trap "rm -rf \"$scratch\"" EXIT
  cat > "$scratch/restored.sqlite3"
  .venv/bin/python -c "
from contextlib import closing
from pathlib import Path
import sqlite3
import sys

source = Path(sys.argv[1]).as_uri() + \"?mode=ro&immutable=1\"
with closing(sqlite3.connect(source, uri=True)) as restored:
    if restored.execute(\"PRAGMA integrity_check\").fetchall() != [(\"ok\",)]:
        raise SystemExit(\"Clavis restore integrity check failed\")
    with closing(sqlite3.connect(\"/data/clavis.sqlite3\")) as live:
        restored.backup(live)
" "$scratch/restored.sqlite3"
' < "$work/restored.sqlite3"
compose up -d --wait clavis-api clavis-backup
```

Confirm readiness and check that the restored slots and expected deletion records are present. Verify any pending NUmer deletions are delivered. Remove the recovery workspace when finished.

## Verify changes

From the repository root:

```sh
./scripts/verify.sh
cd piano_room_app
flutter build web --debug --no-pub --no-web-resources-cdn --output ../build/standalone-web
```

The standalone build is a separate check. The script checks the backend with ruff, mypy, bandit, and pytest with a 90 percent coverage floor. It then generates localization files, checks formatting, analyzes all Flutter packages, runs their tests, checks layer boundaries on both sides, and requires at least 85 percent feature line coverage.

Backend tests cover the booking rules, the window edges, quota and penalties, idempotent retries, double booking at the database, release deadlines, attendance, privacy between students, token verification, signed account events, configuration guards, and error envelopes. Feature tests cover the HTTP client's parsing, error mapping, clock offset, timeouts, and HTTPS rule. They also cover policy boundaries, privacy, conflicts, stale data, lifecycle changes, responsive layouts, large text, light and dark themes, all locales, labels, contrast, and target sizes.

These tests do not replace a physical-device profile run or a manual TalkBack and VoiceOver review.
