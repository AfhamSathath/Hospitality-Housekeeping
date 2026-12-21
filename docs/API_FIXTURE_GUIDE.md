# API Contract & Fixture Configuration Guide

**Server:** `mock_api/server.js` (zero external npm dependencies)  
**Seed Data:** `mock_api/seed.json`  
**Default Address:** `http://0.0.0.0:3000` (Android emulator: `http://10.0.2.2:3000`)

---

## 1. Start & Reset Commands

```bash
# Start server
node mock_api/server.js

# Check health
curl http://localhost:3000/health

# Reset server state to deterministic seed data
curl -X POST http://localhost:3000/__fixture/reset

# Inspect current server rooms, issues, events & processedActionIds
curl http://localhost:3000/__fixture/state
```

---

## 2. Sample Credentials & Seed Data

All accounts share password: **`password123`**

| Staff ID | Username | Role | Assigned Rooms |
| --- | --- | --- | --- |
| `staff-maria` | `maria.santos` | `housekeeper` | `101`, `204`, `305` |
| `staff-david` | `david.chen` | `housekeeper` | `412`, `508` |
| `inspector-elena` | `elena.ross` | `inspector` | Views all; performs `Ready → Inspected` |

| Room | Floor | Type | Priority | Initial Status | Version | Owner | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `101` | 1 | Deluxe King | `High` | `Pending` | `1` | `staff-maria` | VIP early check-in at 13:00 |
| `204` | 2 | Executive Suite | `Urgent` | `Cleaning` | `2` | `staff-maria` | 1 confirmed seed issue (`ISS-2026-0001`) |
| `305` | 3 | Standard Twin | `Normal` | `Ready` | `3` | `staff-maria` | Ready for inspector |
| `412` | 4 | Corner King | `High` | `Pending` | `1` | `staff-david` | Replace pillowcases |
| `508` | 5 | Standard Queen | `Low` | `Inspected` | `4` | `staff-david` | Passed final inspection |

---

## 3. REST Endpoint Contract

| Method | Path | Auth | Purpose & Key Rules |
| --- | --- | --- | --- |
| `GET` | `/health` | No | Server reachability check used by real-time polling |
| `POST` | `/auth/login` | No | Returns `{ token, user }` (`401` on invalid credentials) |
| `POST` | `/auth/logout` | Optional | Invalidates bearer token server-side |
| `GET` | `/me/rooms` | Bearer | Returns only rooms visible to caller's role/assignment |
| `GET` | `/rooms/:id` | Bearer | Returns single room (`403` if assigned to another staff member) |
| `PATCH` | `/rooms/:id/status` | Bearer | Requires `{ status, version, actionId }`. Checks idempotency first, then version (`409`), then role transition (`403`/`400`) |
| `GET` | `/issues` | Bearer | Returns issues scoped to caller's visible rooms |
| `POST` | `/issues` | Bearer | Requires `{ actionId, roomId, category, notes, attachment? }`. Validates notes (≥ 5 chars), MIME (`jpeg/png/webp`), size (≤ 5 MB). Returns `ISS-2026-XXXX` |

---

## 4. Reproducing Failure Scenarios (Deterministic)

Because demo simulation buttons were removed from the staff UI for a clean real-time experience, failure scenarios are reproduced directly via the fixture endpoints:

### A. Version Conflict (`HTTP 409`)
```bash
# While Maria has Room 101 cached at v1:
curl -X POST http://localhost:3000/__fixture/bump-version \
  -H "Content-Type: application/json" \
  -d '{"roomId":"101","status":"Cleaning"}'
```
Next time Maria taps **Start Cleaning** on Room `101`, the server returns `409 VERSION_CONFLICT` with the newer `serverRoom` (`v2`, `Cleaning`). The app stops the action in `Conflict` state and presents **Refresh Server & Discard Stale Action**.

### B. Temporary Network / Server Error (`HTTP 503`)
```bash
curl -X POST http://localhost:3000/__fixture/fault \
  -H "Content-Type: application/json" \
  -d '{"networkFailRemaining":1}'
```
The next protected request fails once with `503 TRANSIENT_NETWORK_ERROR`. The action stays `Retry Pending` and retries with the **same `actionId`**, succeeding on the next attempt with **one server event**.

### C. Expired Session (`HTTP 401`)
```bash
curl -X POST http://localhost:3000/__fixture/fault \
  -H "Content-Type: application/json" \
  -d '{"force401Next":true}'
```
The next protected request returns `401 UNAUTHORIZED`; sync pauses safely while preserving queued actions.

### D. Real Offline Outage
Stop `node mock_api/server.js` (Ctrl+C). Within ~5 seconds the app detects `GET /health` failure and switches automatically to `Offline · Queuing changes locally`. Queue a status change or issue, restart `node mock_api/server.js`, and watch the app auto-reconnect and flush the FIFO queue.
