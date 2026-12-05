# API and security contract

The backend in `backend/` is a FastAPI service. `HttpPianoRoomRepository` is the client for it, and `PianoRoomRepository` is still the boundary the feature depends on.

## Envelope

Booking and operator responses use JSON. A successful student response is `{"data": ..., "meta": {"request_id", "server_time"}}`. A failure is `{"error": {"code", "message", "request_id", "details"?}}`. Operator and health successes omit `server_time`. The account events endpoint returns an empty 204 on success.

The client maps known error codes to localized messages and uses HTTP status for fallback. The API’s `message` is for tools, and the client leaves it out of the UI.

Times are UTC ISO 8601 with a `Z` suffix. A slot id is its start time in the form `2026-09-21T04:00:00.000Z`. Dates such as `monday` are `YYYY-MM-DD` in Asia/Almaty.

## Authentication

Every `/api/v1` route needs `Authorization: Bearer <token>`. The service verifies the token and reads the student from it. Student requests use the token's subject. Operator requests can name a target subject and supply a weekly limit. Authorization comes from the token, and time checks use the server clock.

- Production requires `AUTH_ADAPTER=firebase`. The `numer_identity` library checks the RS256 signature against Google's public certificates, the issuer and audience of `FIREBASE_PROJECT_ID`, the token's timestamps, and sign-in provider. Tokens that fail those checks get `401 token_invalid`. Student and operator access both require a verified `@nu.edu.kz` email, matched case-insensitively. A valid token whose email is unverified or outside the campus domain gets `403 campus_account_required`.
- The Firebase uid identifies the student. Operator access comes only from `FIREBASE_OPERATOR_ROLE` (default `clavis:operator`) in the list claim `FIREBASE_ROLES_CLAIM` (default `numer_roles`). A processed deletion invalidates access locally through [account events](INFRASTRUCTURE.md#account-events).
- Outside production, the legacy `AUTH_ADAPTER=host` mode verifies a JWT against the configured issuer, expiry, audience, and signing key. The host resolver rejects every token if the issuer, audience, or key is missing. The subject claim identifies the student. Operator access comes only from `HOST_OPERATOR_CLAIM` matching `HOST_OPERATOR_VALUE`.
- When Google's certificates cannot be fetched and no usable copy is cached, the firebase adapter answers `503 identity_unavailable` rather than rejecting the token.
- Bookings, booking requests, and weekly limits are keyed on the bare subject, with no issuer. That holds only while a deployment trusts one issuer. Changing the adapter or the project leaves existing rows under the old subjects.
- `AUTH_ADAPTER=development` accepts two fixed tokens, one student and one operator. Startup refuses it in production.

## Student endpoints

| Method and path | Does |
|---|---|
| `GET /api/v1/clock` | Returns the server time as `data.now` |
| `GET /api/v1/weeks/{monday}` | Returns the week: window, quota, seven days of thirteen slots, and the student's own bookings |
| `POST /api/v1/bookings` | Books `{"slotId"}`. Needs `Idempotency-Key`. Returns `201`, or `200` with `Idempotent-Replayed: true` on a retry |
| `POST /api/v1/bookings/{booking_id}/release` | Releases the student's own booking. Repeating it returns `200` |

A slot has `availability` of `available`, `unavailable`, or `own`. `bookingId` is set only on `own`. Another student's name, subject, and booking id are never returned.

## Operator endpoints

| Method and path | Does |
|---|---|
| `GET /api/v1/operator/weeks/{monday}/bookings` | Lists every booking that week, with its subject |
| `POST /api/v1/operator/bookings/{booking_id}/attendance` | Records `completed`, `dropped`, or `no_show` once the slot has started |
| `PUT /api/v1/operator/students/{subject}/weekly-limit` | Sets a student's limit from 0 to 2. Returns `404` with `student_not_found` for a deleted student |

## Error codes

| Code | Status | Client failure |
|---|---|---|
| `slot_taken` | 409 | conflict |
| `quota_exceeded` | 409 | quota |
| `booking_window_closed` | 409 | windowClosed |
| `slot_in_past` | 409 | past |
| `release_deadline_passed` | 409 | releaseDeadline |
| `booking_not_confirmed` | 409 | invalidRequest |
| `slot_invalid`, `week_invalid`, `idempotency_key_invalid`, `idempotency_key_reused`, `request_validation_failed` | 422 | invalidRequest |
| `booking_not_found` | 404 | unavailable |
| `token_missing`, `token_invalid`, `host_auth_unconfigured` | 401 | unavailable |
| `campus_account_required` | 403 | campusAccountRequired |
| `operator_required`, `account_suspended` | 403 | unavailable |
| `attendance_too_early`, `attendance_invalid`, `weekly_limit_invalid` | 409, 422 | operator only |
| `request_body_too_large` | 413 | unavailable |
| `database_unavailable`, `identity_unavailable` | 503 | serviceUnavailable |
| `internal_error` | 500 | serviceUnavailable |

Connection failures, request timeouts, and host token lookup timeouts map to `offline`. Any HTTP 5xx response maps to `serviceUnavailable`. A request for another student's booking returns `booking_not_found` to keep the booking private.

## How a booking is committed

The service opens a SQLite write transaction (`BEGIN IMMEDIATE`), checks the account, and parses the slot against the grid. It checks for an idempotent replay before validating the start time, booking window, slot availability, and quota. Then it inserts the booking and records the key.

A partial unique index allows only one non-released booking per slot, so a double booking fails even if a check above it is wrong. The key is stored with the student and slot, so a retry returns the first booking, and a reused key for another slot is refused.

Server time decides every rule. The client learns the offset from `meta.server_time` and uses it only to move the UI between responses.

## Client checks

The client:

- awaits the host token provider and a session renewal for up to 10 seconds each, and keeps tokens out of feature state and logs
- validates each returned week before showing it
- sends one request id per slot and reuses it after an unclear failure
- maps codes to localized text and never shows server text
- requires HTTPS, except for loopback from a debug build

These are safeguards. The server is the authority.

## Platform boundary

The Android main manifest requests no permissions. Debug and profile manifests request internet for Flutter tooling. A release build that talks to the backend needs internet added by the production host.

The standalone host is a demo. `kDebugMode` blocks access in profile and release builds. A production host must provide a verified session and uses the public feature and remote entry points.
