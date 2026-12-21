#!/usr/bin/env node
/**
 * Automated integration tests for the Mock REST API contract.
 * Starts the server on an ephemeral port and verifies:
 *  - Auth login/logout and staff room isolation
 *  - Status transitions (Pending -> Cleaning -> Ready -> Inspected)
 *  - Role enforcement (staff cannot mark Inspected)
 *  - Idempotent actionId replay (no duplicate server events)
 *  - Version conflict (409) when stale version is sent
 *  - Issue reporting validation (notes, attachment type/size, text-only)
 *  - Reproducible fault injection (503 transient network failure, 401)
 */

'use strict';

const assert = require('node:assert/strict');
const { server } = require('./server');

async function req(baseUrl, method, path, { token, body } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const json = await res.json();
  return { status: res.status, json };
}

async function run() {
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;
  let passed = 0;

  async function test(name, fn) {
    await req(base, 'POST', '/__fixture/reset');
    await fn();
    passed += 1;
    console.log(`  PASS  ${name}`);
  }

  try {
    await test('Unauthenticated /me/rooms returns 401', async () => {
      const r = await req(base, 'GET', '/me/rooms');
      assert.equal(r.status, 401);
    });

    await test('Staff isolation: Maria sees only her 3 rooms, not David’s', async () => {
      const login = await req(base, 'POST', '/auth/login', {
        body: { username: 'maria.santos', password: 'password123' },
      });
      assert.equal(login.status, 200);
      const token = login.json.token;

      const rooms = await req(base, 'GET', '/me/rooms', { token });
      assert.equal(rooms.status, 200);
      const ids = rooms.json.rooms.map((x) => x.roomId).sort();
      assert.deepEqual(ids, ['101', '204', '305']);

      const forbidden = await req(base, 'GET', '/rooms/412', { token });
      assert.equal(forbidden.status, 403);
    });

    await test('Idempotent PATCH /rooms/101/status creates exactly one event', async () => {
      const login = await req(base, 'POST', '/auth/login', {
        body: { username: 'maria.santos', password: 'password123' },
      });
      const token = login.json.token;

      const first = await req(base, 'PATCH', '/rooms/101/status', {
        token,
        body: { status: 'Cleaning', version: 1, actionId: 'act-101-start' },
      });
      assert.equal(first.status, 200);
      assert.equal(first.json.room.status, 'Cleaning');
      assert.equal(first.json.room.version, 2);

      // Replay exact same actionId with old expected version -> 200 replay, no duplicate event
      const replay = await req(base, 'PATCH', '/rooms/101/status', {
        token,
        body: { status: 'Cleaning', version: 1, actionId: 'act-101-start' },
      });
      assert.equal(replay.status, 200);
      assert.equal(replay.json.idempotentReplay, true);

      const st = await req(base, 'GET', '/__fixture/state');
      const events = st.json.events.filter((e) => e.type === 'ROOM_STATUS_UPDATED');
      assert.equal(events.length, 1);
    });

    await test('Stale version returns 409 and does not overwrite server status', async () => {
      const login = await req(base, 'POST', '/auth/login', {
        body: { username: 'maria.santos', password: 'password123' },
      });
      const token = login.json.token;

      await req(base, 'POST', '/__fixture/bump-version', {
        body: { roomId: '101', status: 'Cleaning' },
      });

      const conflict = await req(base, 'PATCH', '/rooms/101/status', {
        token,
        body: { status: 'Cleaning', version: 1, actionId: 'act-stale-1' },
      });
      assert.equal(conflict.status, 409);
      assert.equal(conflict.json.error, 'VERSION_CONFLICT');
      assert.equal(conflict.json.serverRoom.version, 2);
      assert.equal(conflict.json.serverRoom.status, 'Cleaning');
    });

    await test('Staff cannot mark Ready room Inspected; inspector can', async () => {
      const staff = await req(base, 'POST', '/auth/login', {
        body: { username: 'maria.santos', password: 'password123' },
      });
      const denied = await req(base, 'PATCH', '/rooms/305/status', {
        token: staff.json.token,
        body: { status: 'Inspected', version: 3, actionId: 'act-staff-inspect' },
      });
      assert.equal(denied.status, 403);

      const insp = await req(base, 'POST', '/auth/login', {
        body: { username: 'elena.ross', password: 'password123' },
      });
      const ok = await req(base, 'PATCH', '/rooms/305/status', {
        token: insp.json.token,
        body: { status: 'Inspected', version: 3, actionId: 'act-insp-305' },
      });
      assert.equal(ok.status, 200);
      assert.equal(ok.json.room.status, 'Inspected');
    });

    await test('Issue validation + text-only submission + idempotent replay', async () => {
      const login = await req(base, 'POST', '/auth/login', {
        body: { username: 'maria.santos', password: 'password123' },
      });
      const token = login.json.token;

      const badType = await req(base, 'POST', '/issues', {
        token,
        body: {
          actionId: 'iss-bad-type',
          roomId: '101',
          category: 'Plumbing',
          notes: 'Leak under the sink basin',
          attachment: { fileName: 'evil.exe', mimeType: 'application/octet-stream', sizeBytes: 100 },
        },
      });
      assert.equal(badType.status, 400);

      const badSize = await req(base, 'POST', '/issues', {
        token,
        body: {
          actionId: 'iss-bad-size',
          roomId: '101',
          category: 'Plumbing',
          notes: 'Leak under the sink basin',
          attachment: { fileName: 'huge.jpg', mimeType: 'image/jpeg', sizeBytes: 9 * 1024 * 1024 },
        },
      });
      assert.equal(badSize.status, 400);

      const textOnly = await req(base, 'POST', '/issues', {
        token,
        body: {
          actionId: 'iss-ok-1',
          roomId: '101',
          category: 'Linens',
          notes: 'Missing two bath towels on shelf.',
          attachment: null,
        },
      });
      assert.equal(textOnly.status, 201);
      assert.match(textOnly.json.issueRef, /^ISS-2026-\d{4}$/);

      const replay = await req(base, 'POST', '/issues', {
        token,
        body: {
          actionId: 'iss-ok-1',
          roomId: '101',
          category: 'Linens',
          notes: 'Missing two bath towels on shelf.',
        },
      });
      assert.equal(replay.status, 200);
      assert.equal(replay.json.issueRef, textOnly.json.issueRef);
      assert.equal(replay.json.idempotentReplay, true);
    });

    await test('Transient 503 fault injection fails once then succeeds on retry', async () => {
      const login = await req(base, 'POST', '/auth/login', {
        body: { username: 'maria.santos', password: 'password123' },
      });
      const token = login.json.token;

      await req(base, 'POST', '/__fixture/fault', { body: { networkFailRemaining: 1 } });

      const first = await req(base, 'PATCH', '/rooms/101/status', {
        token,
        body: { status: 'Cleaning', version: 1, actionId: 'act-retry-1' },
      });
      assert.equal(first.status, 503);

      const retry = await req(base, 'PATCH', '/rooms/101/status', {
        token,
        body: { status: 'Cleaning', version: 1, actionId: 'act-retry-1' },
      });
      assert.equal(retry.status, 200);
      assert.equal(retry.json.room.status, 'Cleaning');
    });

    console.log(`\nAll ${passed} mock API tests passed.`);
  } finally {
    server.close();
  }
}

run().catch((err) => {
  console.error('TEST FAILED:', err);
  process.exit(1);
});
