# 3–5 Minute Demo Recording Script & Interview Notes

Use this script for the required **3–5 minute screen-recorded demonstration** (Section 10) covering the main workflow, real-time sync, offline recovery, conflict handling, and logout isolation.

---

## Pre-Recording Setup
```bash
# Terminal 1: reset and run the live mock REST API
node mock_api/server.js

# Terminal 2: verify app is installed on emulator-5554
adb devices
```
Keep a second terminal open for the conflict `curl` command and `GET /__fixture/state` inspection.

---

## Recording Timeline (≈ 4 minutes)

### 0:00 – 0:45 | Login & Staff Isolation
1. Open **Housekeeping Companion** on Pixel 5 (`emulator-5554`).
2. Tap the top-right **gear icon** briefly to show the live server URL (`http://10.0.2.2:3000`).
3. Sign in as **`maria.santos`** / **`password123`**.
4. Point out:
   - Only Maria's 3 assigned rooms appear (`101`, `204`, `305`). David's rooms (`412`, `508`) are hidden.
   - Live status bar: `Live · Real-time sync active`.
   - Shift progress bar and status/priority filters.

### 0:45 – 1:45 | Normal Workflow & Issue Reporting
1. Open **Room `101`** (`Pending`, `v1`) and tap **Start Cleaning**.
2. Show the status immediately updates to `Cleaning` (`v2`) and progress counters update.
3. Tap **Report Issue**, select category **`Linens`**, type `"Missing bath towel on shelf"`, tap **Attach Photo** (note permission is requested only now), and submit.
4. Show the **Confirmed** card with server-assigned reference (`ISS-2026-0002`).

### 1:45 – 2:45 | Offline Queue & Recovery (Failure Scenario #1)
1. Stop `node mock_api/server.js` (Ctrl+C).
2. Within ~5 seconds the status bar switches automatically to **`Offline · Queuing changes locally`**.
3. Open **Room `101`** and tap **Mark Ready** → queued as **`Pending Sync`** (NOT labeled Confirmed!).
4. Open the **Sync Queue** icon in the AppBar to show the stable UUID `actionId`, `expectedVersion`, `actorStaffId`, and FIFO timestamp.
5. Restart `node mock_api/server.js`.
6. Watch the app auto-reconnect and flush the queue to **`Confirmed`** — verify in terminal with:
   ```bash
   curl http://localhost:3000/__fixture/state
   ```
   Show **exactly one** `ROOM_STATUS_UPDATED` event for that `actionId`.

### 2:45 – 3:40 | Version Conflict `409` Recovery (Failure Scenario #2)
1. Bump Room `204` on the server:
   ```bash
   curl -X POST http://localhost:3000/__fixture/bump-version \
     -H "Content-Type: application/json" \
     -d '{"roomId":"204","status":"Ready"}'
   ```
2. Before the next 5-second poll (or quickly inside **Room `204`**), tap **Mark Ready**.
3. Show the **Version Conflict Detected (409)** card comparing local expected version vs server version — **no blind overwrite**.
4. Tap **Refresh Server & Discard Stale Action** to recover cleanly.

### 3:40 – 4:15 | Logout Isolation & Inspector Role
1. Tap **Sign Out** → confirm cache cleanup dialog.
2. Sign in as **`david.chen`** / **`password123`** → sees only Rooms `412` and `508`, empty queue.
3. Sign out and sign in as **`elena.ross`** / **`password123`** (Inspector) → open a `Ready` room and tap **Mark Inspected (Inspector)**.

---

## Interview Review Notes & AI Disclosure (Section 12)
- **Why zero-dependency Node.js mock API?** Anyone can run `node mock_api/server.js` without `npm install`, and it enforces real HTTP status codes (`409`, `403`, `401`, `503`), idempotency, and event logs.
- **Why `SharedPreferences`?** Fast, reliable key-value persistence for a prototype with strict per-user key namespacing (`hk_rooms_<staffId>`, `hk_queue_<staffId>`). In production, this would be upgraded to encrypted SQLite/Drift + `flutter_secure_storage`.
- **AI / Tool Assistance Disclosure:** Architecture scaffolding, Dart/Node.js implementation, automated tests, and documentation were assisted by an AI coding agent and verified locally via `node mock_api/test_api.js`, `flutter analyze`, `flutter test`, and `flutter build apk --debug`.
