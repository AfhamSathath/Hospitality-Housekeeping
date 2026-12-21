# Test Evidence Report (APP-03 Section 8)

**Date:** 2026-12-21  
**Build Verified:** `build/app/outputs/flutter-apk/app-debug.apk`  
**Static Analysis:** `flutter analyze` → `No issues found!`

---

## 1. Automated Test Commands

```bash
# Mock REST API integration suite (7 tests)
node mock_api/test_api.js

# Flutter static analysis
flutter analyze

# Flutter unit & widget test suite (7 tests)
flutter test
```

---

## 2. Acceptance Criteria Evidence Matrix

| Test ID | Preconditions | Action / Input | Expected Result | Actual Result | Status |
| --- | --- | --- | --- | --- | --- |
| **AC-01** | Logged in as `maria.santos`; offline | Queue `Room 101 → Cleaning` and text-only issue (`Linens`); simulate app restart (new `AppController`, same `SharedPreferences`); reconnect & sync; retry same `actionId` | Queue persists across restart; sync emits exactly `1` status event and `1` issue event; issue receives `ISS-2026-XXXX` ref; explicit retry does not duplicate | Verified automatically: `confirmedStatusEventCount == 1`, `confirmedIssueEventCount == 1`, `issueRef` matched `^ISS-2026-\d{4}$`, retry left count at `1` | **PASS** |
| **AC-02** | Logged in as `maria.santos`; `Room 101` at `v1` | Bump server to `v2` (`Cleaning`); attempt status update with stale `expectedVersion=1` | Server returns `409 VERSION_CONFLICT`; action stops in `SyncState.conflict` with `conflictServerRoom`; refresh & discard recovers cleanly without blind overwrite | Verified automatically in both `flutter test` (`AC-02`) and `node mock_api/test_api.js` | **PASS** |
| **AC-03** | Logged in as `maria.santos`; photo permission denied | Request photo permission (denied); submit text-only issue; validate `doc.pdf` (`application/pdf`) and `huge.png` (`6 MB`) | Denied permission allows text-only submission without crash; invalid MIME and > 5 MB files rejected | Verified automatically in both `flutter test` (`AC-03`) and `node mock_api/test_api.js` | **PASS** |
| **AC-04** | Accounts `maria.santos` & `david.chen` | Check Maria's rooms; queue offline update; logout; login as David | Maria sees only `101, 204, 305`; logout wipes cached rooms & queue in memory and `SharedPreferences`; David sees only `412, 508` and empty queue | Verified automatically in `flutter test` (`AC-04`) and server `403` isolation check in `mock_api/test_api.js` | **PASS** |
| **API-503** | `networkFailRemaining: 1` injected | Send `PATCH /rooms/101/status` with `actionId`; retry same `actionId` | First attempt returns `503` (`SyncState.retrying`, `0` events); retry succeeds (`200`, `1` event) | Verified automatically in `flutter test` and `mock_api/test_api.js` | **PASS** |
| **ROLE-01** | `maria.santos` (staff) vs `elena.ross` (inspector) | Transition `Room 305` `Ready → Inspected` | Staff rejected with `403 INSPECTOR_REQUIRED`; Inspector succeeds with `200`, status `Inspected` | Verified automatically in `flutter test` and `mock_api/test_api.js` | **PASS** |
| **UI-01** | Clean app launch | Enter `maria.santos` / `password123`, tap `Sign In` | Shows `Assigned Rooms`, `Room 101`, `Room 204`, `Room 305`; hides `Room 412` and `Room 508`; demo flask button absent | Verified automatically in widget test (`test/widget_test.dart`) | **PASS** |

---

## 3. Manual / Pending Checks (Honest Disclosure)

The following items are **manual-only** or intentionally left for the candidate to record before final submission:

| Item | Status | Notes |
| --- | --- | --- |
| **3–5 minute screen-recorded walkthrough** | Manual / Pending | Record on `emulator-5554` or a physical Android device following `docs/DEMO_SCRIPT.md`. |
| **TalkBack / font-scale accessibility pass** | Manual / Pending | Semantic labels are implemented on all status/priority/sync badges; manual TalkBack sweep recommended. |
| **Physical device LAN connectivity test** | Manual / Pending | Verified on Android emulator (`emulator-5554` using `10.0.2.2:3000`). |
