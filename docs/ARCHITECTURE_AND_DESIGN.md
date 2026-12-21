# Architecture, Queue Design & Cache Strategy

**Project:** Hospitality Housekeeping Companion (APP-03)  
**Stack:** Flutter `3.41.9` (Dart `3.11.5`) + zero-dependency Node.js `v24.14.0` REST API

---

## 1. Screen & Navigation Flow

```mermaid
flowchart LR
  Login["Login Screen\n(Credentials + Server URL dialog)"] --> Rooms["Assigned Rooms\n(Live sync, progress counters, filters)"]
  Rooms --> Detail["Room Detail\n(Metadata, allowed actions, 409 conflict card)"]
  Rooms --> Queue["Offline Sync Queue\n(FIFO order, actionId, retry/resolve)"]
  Detail --> Issue["Issue Report Form\n(Category, notes, optional photo, states)"]
  Rooms --> Logout["Sign Out Dialog\n(Clears cached rooms & queue)"]
  Logout --> Login
```

---

## 2. Layered Architecture

| Layer | Files | Responsibility |
| --- | --- | --- |
| **Domain Models** | `lib/models/models.dart` | Immutable `StaffUser`, `RoomAssignment`, `IssueReport`, `IssueAttachment`, `QueueItem`, `SyncState`, `AuthSession`. |
| **API Contract** | `lib/services/housekeeping_api.dart` | Abstract interface + `ApiException` classifying `409` conflict, `401` unauthorized, and transient (`0`/`502`/`503`/`504`) errors. |
| **Live HTTP Client** | `lib/services/http_housekeeping_api.dart` | Calls the running Node.js REST API (`GET /health`, auth, rooms, status updates, issues). |
| **Test Fixture Adapter** | `lib/services/embedded_mock_api.dart` | Parity in-process adapter used exclusively by automated tests in `test/widget_test.dart`. |
| **Persistence** | `lib/services/local_store.dart` | Per-user namespaced `SharedPreferences` storage for session, room cache, timestamps, and offline queue. |
| **Permissions & Validation** | `lib/services/photo_permission_service.dart` | On-demand photo permission check (never requested at launch), MIME allowlist (`image/jpeg`, `image/png`, `image/webp`), and 5 MB max size validation. |
| **State & Sync Engine** | `lib/state/app_controller.dart` | `ChangeNotifier` managing auth, filters, real-time 5-second health/data polling, FIFO offline queue, idempotent retries, and conflict recovery. |
| **Presentation** | `lib/ui/screens/*.dart`, `lib/ui/widgets/status_badges.dart`, `lib/ui/theme.dart` | Material 3 UI with accessible semantic labels, distinct status/sync badges, and clear loading/error/empty states. |

---

## 3. Offline Queue Design & State Machine

Every status transition and issue submission is wrapped in a persistent `QueueItem`:

```json
{
  "actionId": "550e8400-e29b-41d4-a716-446655440000",
  "type": "statusUpdate",
  "roomId": "101",
  "actorStaffId": "staff-maria",
  "expectedVersion": 1,
  "createdAt": "2026-12-21T10:15:00.000Z",
  "payload": { "status": "Cleaning" },
  "syncState": "pendingSync",
  "attempts": 0,
  "lastError": null,
  "serverEventId": null,
  "issueRef": null
}
```

### Key Guarantees
1. **Stable Idempotency Key (`actionId`)**: Generated once with UUID v4 when the user submits. Retries reuse the **exact same `actionId`**, so the server checks `processedActions` before mutating state and never emits duplicate events.
2. **FIFO Ordering**: On reconnect or manual sync, queued actions are sorted by `createdAt` ascending and processed sequentially.
3. **Persistence Across Restarts**: Every mutation and state transition is written to `SharedPreferences` under `hk_queue_<staffId>`. Recreating `AppController` restores the queue intact.
4. **No False Confirmation**: Queued actions display `Pending Sync` or `Retry Pending` — never `Confirmed` — until the server responds `2xx` with an `eventId` (and `issueRef` for issues).
5. **Safe Conflict Handling (`HTTP 409`)**: If `expectedVersion !== room.version`, the server rejects the update with `409 VERSION_CONFLICT` and returns `serverRoom`. The client stops that item in `SyncState.conflict` and displays a side-by-side comparison offering **Refresh Server & Discard Stale Action** — never blind overwrite.

```mermaid
stateDiagram-v2
  [*] --> saved: Draft form
  saved --> pendingSync: User submits
  pendingSync --> syncing: Online / reconnect
  syncing --> confirmed: HTTP 200 / 201 (eventId / issueRef)
  syncing --> retrying: Network error / 503
  retrying --> syncing: Auto or manual retry (same actionId)
  syncing --> conflict: HTTP 409 (stale version)
  conflict --> [*]: Refresh server & discard stale
  syncing --> pendingSync: HTTP 401 (sync paused, queue preserved)
  syncing --> failed: HTTP 400 / 403 validation or role error
```

---

## 4. Real-Time Sync & Connectivity Strategy

While authenticated (`enableRealtimePolling: true`), `AppController` runs a 5-second background tick:
1. Calls `GET /health` with a 2.5s timeout.
2. If unreachable → automatically switches status to `Offline · Queuing changes locally`.
3. If reachable again → switches back to `Live · Real-time sync active`, automatically flushes any queued FIFO actions, and silently refreshes `GET /me/rooms` so changes from other users/inspectors appear in real time.
4. Timer is safely cancelled on `logout()` and `dispose()`.

---

## 5. State, Cache & Privacy Isolation Strategy

| Key Pattern | Contents | Lifecycle |
| --- | --- | --- |
| `hk_active_session` | Bearer token & `StaffUser` metadata | Saved on login; deleted on logout |
| `hk_rooms_<staffId>` | Cached rooms scoped strictly to `<staffId>` | Updated on sync; **deleted on logout** |
| `hk_last_sync_<staffId>` | UTC ISO timestamp of last successful sync | Updated on sync; **deleted on logout** |
| `hk_queue_<staffId>` | Persistent offline queue for `<staffId>` | Updated on enqueue/sync; **deleted on logout** |
| `hk_api_base_url` | Server base URL (default `http://10.0.2.2:3000`) | Persisted across sessions |

Switching from `maria.santos` to `david.chen` guarantees zero leaked rooms, timestamps, or queued mutations — both in local storage and on the server API.

---

## 6. Android Build & Install Instructions

```bash
# 1. Start the mock REST API on host port 3000
node mock_api/server.js

# 2. Resolve Flutter dependencies
flutter pub get

# 3. Build debug APK
flutter build apk --debug
# Output: build/app/outputs/flutter-apk/app-debug.apk

# 4. Install & launch on Android emulator or device
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -n com.neirah.housekeeping.housekeeping_companion/.MainActivity
```

> **Emulator networking:** `http://10.0.2.2:3000` maps to `localhost:3000` on the host machine. On a physical phone over Wi-Fi, tap the gear icon on the Login screen and enter your host LAN IP (e.g., `http://192.168.1.x:3000`).
