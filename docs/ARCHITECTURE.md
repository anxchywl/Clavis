# Architecture

## Packages

`piano_room_app -> piano_room_feature -> numer_ui`, and the feature talks to `backend/` over HTTP.

The host owns identity, theme, locale, clock, policy, and repository setup. The feature does not create a `MaterialApp` or handle authentication.

In remote mode the host supplies `idToken({forceRefresh})`, awaited before each HTTP attempt, and `onSessionExpired`, called once per request on a 401. The repository keeps the provider without storing the token. If the host renews the session and returns true, the repository asks the provider for a token again and retries once. A false return or a second 401 reports the service as unavailable. The optional `onBooked` and `onReleased` callbacks of `PianoRoomFeature` run as soon as the service accepts a change, before the schedule reloads, even if the feature has closed or the week has changed meanwhile. A change that finishes after the mounted feature switched to another student is not reported. A host that removes the feature on sign-out receives the late callback and checks the account itself. The optional `onWeekLoaded` callback gets every complete week the service answers, with the student's own bookings, so a host can put right what a lost answer left wrong. A failed or empty load is not reported, nor an answer that may be older than a booking or release: the week is then loaded again.

`numer_ui` comes from the NUmer repository by git tag, from its packages/numer_ui directory, and is changed only there. The feature uses `package:numer_ui/numer_ui.dart`, which reads the host theme, so a host builds that theme with `NumerTheme.build`.

## Layers

- Domain is pure Dart. It contains models, policy, timezone rules, failures, validation, and the repository interface.
- Application contains the controller and scope. It depends only on domain interfaces.
- Data contains the HTTP repository, the mock repository, and demo fixtures. `piano_room_feature/lib/piano_room_remote.dart` and `piano_room_feature/lib/piano_room_development.dart` are the two factories a host can import.
- Presentation contains the week and the sheet of one hour. It never imports data code.

`PianoRoomFeature` creates and disposes the controller. It replaces the controller when the session's student id, policy, or repository changes. Old responses cannot update another week or session. Loads run one at a time, and rapid navigation keeps only the latest selected week.

The service books one slot per request, so two picked hours are two requests one after the other, each with its own request ID. A conflict on one does not stop the other; any other failure does, and the picks that are left stay for a retry. An accepted booking is shown as the student's own even when the refresh after it fails.

Repository results are checked before the UI uses them. The check covers the requested week, day and slot order, IDs, booking references, quota, and student privacy.

## Mutations

Booking is not optimistic. The UI waits for repository confirmation.

A booking request keeps the same secure random request ID after an unclear network failure. The server stores it as the `Idempotency-Key`. Reusing that ID with another slot is rejected. Repeating it returns the first booking in its current state, so a retry never books twice. When that booking is already released, for example after a release whose answer was lost, the app sends the hour once more with a new ID. Release retries are safe.

The backend checks and writes inside one database transaction, backed by a unique index on active slots. The mock does the same without an asynchronous gap, which only models one process.

## Time, loading, and refresh

Calendar rules use IANA data for Asia/Almaty on both sides. The host provides the clock. In remote mode that clock is the device time corrected by the offset from the last response, and every rule is decided again on the server with its own time.

The first load shows a static skeleton with one loading announcement. Cached content stays visible during refresh. A refresh failure keeps that content and shows a retry action.

The timer defaults to 30 seconds. It reloads an open window while the schedule is idle, also after a load that failed. Closed and upcoming windows update time-based UI without a periodic network request. A second timer waits for the exact opening on Sunday by the server-corrected clock, plus a random delay of up to a second for each phone, and then loads the opened week if it is on screen. The timers pause when the app is inactive, and resuming triggers a reload if a load or submission is not already in progress.

The schedule uses existing numer_ui tokens. The sheet is scrollable and safe-area aware. Text inside the week grid grows up to 1.3 times, so seven columns still fit; all other text is not clamped. The screen and the sheet respect the platform’s reduced-motion setting.

## Backend

`backend/app/` follows these layers:

- `backend/app/domain/` holds the room rules, booking model, and typed errors. It imports no framework and no database.
- `backend/app/application/` holds the booking service and the store and clock protocols. It does not import the web layer or the store.
- `backend/app/infrastructure/` holds the SQLite store, clocks, and token resolvers. `AUTH_ADAPTER` selects `host`, `firebase`, or `development`. The Firebase resolver wraps `numer_identity`, pinned by git tag from NUmer. `backend/app/main.py` passes through an optional key source for testing. The account events route also uses the library to verify signatures.
- `backend/app/api/` holds the routes, request schemas, and the error envelope. It never names the store.

The store knows a student only as a subject string with no issuer, so a deployment trusts exactly one issuer. A second one would need the issuer in the schema.

NUmer sends signed account events to the [account events endpoint](INFRASTRUCTURE.md#account-events). The handler verifies the timestamp and raw body with `numer_identity.verify_account_event` before decoding the event. The booking service handles and records it in one write transaction, so a repeated delivery changes nothing.

Boundary tests enforce these rules. SQLite suits one process on one host. A second replica would need a shared database behind the same store protocol.

