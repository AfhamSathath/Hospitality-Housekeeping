# Hospitality Housekeeping Companion (APP-03)

Offline-first Flutter staff prototype for daily hotel room-cleaning assignments, issue reporting, idempotent offline synchronization, version-conflict recovery, and strict per-user data isolation.

Built for the **Neirah Tech Solution — Candidate Task Brief (APP-03 / Mobile App Development)**.

---

## 1. Key Features & Scope Coverage

- **Staff Authentication & Role Isolation**
  - Staff see **only** their assigned rooms (`GET /me/rooms`, enforced server-side on `GET /rooms/:id` and `PATCH /rooms/:id/status`).
  - Housekeepers transition `Pending → Cleaning → Ready`.
  - Only an authorized **Inspector** account (`elena.ross`) can transition `Ready → Inspected`.
- **Assigned Rooms Dashboard**
  - Room number, type, floor, priority (`Urgent`, `High`, `Normal`, `Low`), confirmed server status, version number, and updated timestamp.
  - Shift progress bar & counters (`Pending`, `Cleaning`, `Ready`, `Inspected`) derived strictly from **confirmed** server state.
  - Search + Status/Priority filter chips, pull-to-refresh, loading/error/empty states.
- **Room Detail & Safe Status Actions**
  - Displays room metadata, server version, allowed actions for the signed-in role, pending local update indicator, and room issue list.
  - **Version Conflict (HTTP 409) Review Card**: compares local queued action vs latest server version/status and offers **Refresh Server & Discard Stale Action** — never blind overwrite.
- **Issue Reporting**
  - Category dropdown, validated notes (5–500 chars), optional **synthetic photo** picker.
  - **On-demand photo permission**: never requested at app launch; only when tapping *Attach Synthetic Photo*.
  - Denied photo permission never crashes or blocks **text-only** issue submission.
  - File type (`image/jpeg`, `image/png`, `image/webp`) and size (≤ 5 MB) validation with reproducible invalid samples (`.pdf`, `8.2 MB`).
  - Distinct visual states: `Saved` (draft), `Pending Sync` (queued offline, no ref), `Confirmed` (server-assigned `ISS-2026-XXXX` reference).
- **Persistent Offline Queue & Idempotent Sync**
  - Every queued mutation stores a stable UUID v4 `actionId`, `expectedVersion`, `actorStaffId`, and UTC `createdAt` in `SharedPreferences` (survives app restarts).
  - Reconnect sync processes items **FIFO**.
  - Transient network / `503` errors move the item to `Retry Pending` and retry with the **exact same `actionId`**, guaranteeing zero duplicate server events.
  - HTTP `401` pauses sync safely while preserving queued actions.
  - Logout clears the active session, private cached rooms, and queued actions so switching accounts proves full isolation.
- **Real-Time Live Sync & Automatic Offline Recovery**
  - Polls `GET /health` every 5 seconds while signed in to detect server connectivity automatically (no manual simulation toggle).
  - Switches automatically to `Offline · Queuing changes locally` when the server is unreachable, and auto-reconnects + flushes the FIFO queue when it returns.
  - Refreshes `GET /me/rooms` silently so updates from other staff/inspectors appear in real time.

---

## 1B. Submission Documentation Package

All required APP-03 deliverables are organized under `docs/`:

- [docs/ARCHITECTURE_AND_DESIGN.md](docs/ARCHITECTURE_AND_DESIGN.md) — Screen/navigation flow, layered architecture, offline queue design & state machine, real-time sync, per-user cache isolation, and Android build/install instructions.
- [docs/API_FIXTURE_GUIDE.md](docs/API_FIXTURE_GUIDE.md) — Full REST endpoint contract, sample credentials, seed data table, and `curl` commands to reproduce `409`, `503`, `401`, and offline recovery scenarios.
- [docs/TEST_EVIDENCE.md](docs/TEST_EVIDENCE.md) — Formal Section 8 Test Evidence Matrix (Test ID, Preconditions, Action/Input, Expected, Actual, Pass/Fail) and honest manual-check notes.
- [docs/DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md) — Step-by-step **3–5 minute screen-recording script** and interview review notes.
- [docs/screenshots/app_screen.png](docs/screenshots/app_screen.png) — Live Android emulator screenshot (`emulator-5554`).

---

## 2. Screen & Navigation Flow

```mermaid
flowchart LR
  Login["Login Screen\n(Demo accounts & API config)"] --> Rooms["Assigned Rooms\n(Filters, progress, offline toggle)"]
  Rooms --> Detail["Room Detail\n(Allowed actions, 409 conflict card)"]
  Rooms --> Queue["Offline Sync Queue\n(FIFO, actionId, retry, resolve)"]
  Rooms --> Fixtures["Demo Fixtures Sheet\n(409, 503, 401, offline, photo deny)"]
  Detail --> Issue["Issue Report Form\n(Validation, synthetic photo, states)"]
  Rooms --> Logout["Logout Dialog\n(Clears cached rooms & queue)"]
  Logout --> Login
```

---

## 3. Dependency Versions

| Layer | Package / Runtime | Version |
| --- | --- | --- |
| Flutter | Stable channel | `3.41.9` |
| Dart | SDK | `3.11.5` |
| HTTP Client | `http` | `^1.2.2` (resolved `1.7.0`) |
| Persistence | `shared_preferences` | `^2.3.3` (resolved `2.5.6`) |
| Formatting | `intl` | `^0.20.2` (resolved `0.20.3`) |
| Stable IDs | `uuid` | `^4.5.1` (resolved `4.7.0`) |
| Mock REST API | Node.js (zero npm deps) | `v24.14.0` |

---

## 4. Sample Credentials & Seed Data

All demo accounts use password: **`password123`**

| Staff ID | Username | Name | Role | Assigned Rooms |
| --- | --- | --- | --- | --- |
| `staff-maria` | `maria.santos` | Maria Santos | Housekeeper | `101`, `204`, `305` |
| `staff-david` | `david.chen` | David Chen | Housekeeper | `412`, `508` |
| `inspector-elena` | `elena.ross` | Elena Ross | Inspector | Can view all; inspects `Ready` rooms |

Seed rooms (`mock_api/seed.json`):
- **101** — Deluxe King — `High` — `Pending` (v1) → Maria
- **204** — Executive Suite — `Urgent` — `Cleaning` (v2) → Maria *(1 confirmed seed issue `ISS-2026-0001`)*
- **305** — Standard Twin — `Normal` — `Ready` (v3) → Maria
- **412** — Corner King — `High` — `Pending` (v1) → David
- **508** — Standard Queen — `Low` — `Inspected` (v4) → David

---

## 5. Architecture & Storage Strategy

- `lib/models/models.dart` — Immutable models: `StaffUser`, `RoomAssignment`, `IssueReport`, `IssueAttachment`, `QueueItem`, `SyncState`, `AuthSession`.
- `lib/services/housekeeping_api.dart` — Shared API interface matching the APP-03 endpoint contract (`GET /me/rooms`, `GET /rooms/:id`, `PATCH /rooms/:id/status`, `POST /issues`, auth, fixtures).
- `lib/services/http_housekeeping_api.dart` — Live HTTP client talking to `mock_api/server.js`.
- `lib/services/embedded_mock_api.dart` — Parity in-process fixture adapter for automated tests and standalone APK demos.
- `lib/services/local_store.dart` — Namespaced `SharedPreferences` cache (`hk_rooms_<staffId>`, `hk_queue_<staffId>`). Logout immediately removes active session, cached rooms, sync timestamp, and queued items for the departing user.
- `lib/services/photo_permission_service.dart` — On-demand photo permission state machine + MIME/size validator + synthetic test samples.
- `lib/state/app_controller.dart` — `ChangeNotifier` managing auth, filters, connectivity, FIFO offline queue, idempotent sync retries, conflict handling, and demo fault triggers.

---

## 6. Setup & Run Instructions

### A. Run the Zero-Dependency Mock REST API
```bash
node mock_api/server.js
```
The server starts on `http://0.0.0.0:3000`.
- Android emulator URL: `http://10.0.2.2:3000`
- Reset demo state anytime:
```bash
curl -X POST http://localhost:3000/__fixture/reset
```

### B. Run the Flutter App
```bash
flutter pub get
flutter run
```
On the **Login Screen**, the app connects directly to the live REST API (`http://10.0.2.2:3000` on Android emulator). Tap the top-right **gear icon** to change the server URL if running on a physical device over Wi-Fi.

### C. Build Android APK
```bash
flutter build apk --debug
# Output: build/app/outputs/flutter-apk/app-debug.apk
```
Install on a connected device/emulator:
```bash
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

---

## 7. Automated Tests & Acceptance Evidence

### Test Commands
```bash
node mock_api/test_api.js
flutter analyze
flutter test
```

### Acceptance Criteria Evidence Table (Section 8 Format)

| Test ID | Preconditions | Action / Input | Expected Result | Actual Result | Status |
| --- | --- | --- | --- | --- | --- |
| **AC-01** | Logged in as `maria.santos`; offline mode enabled | Queue `Room 101 → Cleaning` and text-only issue; simulate app restart; reconnect & sync; retry same `actionId` | Queue persists across restart; sync confirms both once (`1` status event, `1` issue event); issue receives `ISS-2026-XXXX` ref; retry does not duplicate | Verified via `flutter test` (`AC-01`) and `node mock_api/test_api.js` (idempotent replay) | PASS |
| **AC-02** | Logged in as `maria.santos`; `Room 101` cached at `v1` | Bump server version (`v2`, `Cleaning`); submit update with stale `expectedVersion=1` | Server returns `409 VERSION_CONFLICT`; local item stops in `conflict` state; UI offers Refresh & Discard instead of blind overwrite | Verified via `flutter test` (`AC-02`) and `node mock_api/test_api.js` | PASS |
| **AC-03** | Logged in as `maria.santos`; photo permission simulated as denied | Tap *Attach Synthetic Photo*; submit text-only issue; validate `.pdf` and `8.2 MB` PNG | Denied permission shows notice without crash; text-only issue confirms; invalid MIME/size rejected | Verified via `flutter test` (`AC-03`) and `node mock_api/test_api.js` | PASS |
| **AC-04** | Two accounts (`maria.santos`, `david.chen`) | Inspect Maria's rooms; queue offline action; logout; login as David | Maria sees only `101, 204, 305`; logout clears cached rooms & queue; David sees only `412, 508` and empty queue | Verified via `flutter test` (`AC-04`) and `node mock_api/test_api.js` | PASS |
| **API-503** | Inject `networkFailRemaining: 1` | Submit `Room 101 → Cleaning`, then retry same `actionId` | First attempt returns `503` (`Retry Pending`, 0 events); retry succeeds (`200`, 1 event) | Verified via `flutter test` and `node mock_api/test_api.js` | PASS |
| **ROLE-01** | Logged in as `maria.santos` vs `elena.ross` | Attempt `Ready → Inspected` on Room `305` | Staff denied (`403 INSPECTOR_REQUIRED`); Inspector succeeds (`200`, status `Inspected`) | Verified via `flutter test` and `node mock_api/test_api.js` | PASS |

---

## 8. Assumptions, Limitations & AI Disclosure

- **Assumptions**
  - All hotel rooms, staff accounts, and issues are fictional seed data.
  - Synthetic photo attachments transmit validated metadata (`fileName`, `mimeType`, `sizeBytes`, `synthetic: true`) instead of binary multipart uploads, keeping the local prototype lightweight and deterministic.
- **Known Limitations**
  - `SharedPreferences` is used for local queue/cache persistence (adequate for prototype scale; production would use encrypted SQLite/Drift + `flutter_secure_storage` for tokens).
  - Offline/online state is controlled via an explicit UI toggle for reproducible demos rather than OS radio-loss events.
  - Manual checks still recommended on a physical Android device or emulator: visually inspect the demo fixture sheet, run a screen recording of the 3–5 minute walkthrough, and verify TalkBack focus order.
- **AI / Tool Assistance Disclosure (Section 12)**
  - Architecture scaffolding, code generation, automated tests, and documentation were assisted by an AI coding agent and verified locally via `node mock_api/test_api.js`, `flutter analyze`, and `flutter test`.
