#!/usr/bin/env node
/**
 * Hospitality Housekeeping Companion — Zero-Dependency Mock REST API
 *
 * Implements the APP-03 endpoint contract:
 *   POST   /auth/login
 *   POST   /auth/logout
 *   GET    /me/rooms
 *   GET    /rooms/:id
 *   PATCH  /rooms/:id/status    (requires expected version + stable actionId)
 *   POST   /issues              (idempotent by actionId; optional attachment metadata)
 *   GET    /issues              (scoped to caller's rooms/role)
 *
 * Reproducible test/demo fixture endpoints:
 *   GET    /health
 *   GET    /__fixture/state
 *   POST   /__fixture/reset
 *   POST   /__fixture/bump-version
 *   POST   /__fixture/fault
 *
 * Usage:
 *   node mock_api/server.js
 *   PORT=3000 HOST=0.0.0.0 node mock_api/server.js
 */

'use strict';

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const SEED_PATH = path.join(__dirname, 'seed.json');
const PORT = Number(process.env.PORT || 3000);
const HOST = process.env.HOST || '0.0.0.0';

const ALLOWED_TRANSITIONS = {
  Pending: ['Cleaning'],
  Cleaning: ['Ready'],
  Ready: ['Inspected'],
  Inspected: [],
};

const VALID_ISSUE_CATEGORIES = [
  'Plumbing',
  'Electrical',
  'Linens',
  'Appliance',
  'Cleanliness',
  'Safety',
  'Other',
];

const MAX_ATTACHMENT_BYTES = 5 * 1024 * 1024; // 5 MB
const ALLOWED_MIME_TYPES = ['image/jpeg', 'image/png', 'image/webp'];

function loadSeed() {
  return JSON.parse(fs.readFileSync(SEED_PATH, 'utf8'));
}

function createState() {
  const seed = loadSeed();
  return {
    users: seed.users.map((u) => ({ ...u })),
    rooms: seed.rooms.map((r) => ({ ...r })),
    issues: seed.issues.map((i) => ({ ...i })),
    sessions: new Map(), // token -> staffId
    processedActions: new Map(), // actionId -> cached response body
    events: [], // audit log of confirmed server events
    issueSequence: seed.issues.length + 1,
    fault: {
      // If > 0, next N protected API requests fail with transient 503
      networkFailRemaining: 0,
      // If true, next protected API request returns 401
      force401Next: false,
      // If true, next PATCH /rooms/:id/status returns 409
      force409Next: false,
    },
  };
}

let state = createState();

function sendJson(res, statusCode, payload) {
  const body = JSON.stringify(payload, null, 2);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PATCH, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Action-Id',
  });
  res.end(body);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total > 2 * 1024 * 1024) {
        reject(Object.assign(new Error('Request body too large'), { statusCode: 413 }));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (chunks.length === 0) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        reject(Object.assign(new Error('Invalid JSON body'), { statusCode: 400 }));
      }
    });
    req.on('error', reject);
  });
}

function publicUser(user) {
  const { password, ...rest } = user;
  return rest;
}

function requireAuth(req) {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) {
    return null;
  }
  const token = header.slice('Bearer '.length).trim();
  const staffId = state.sessions.get(token);
  if (!staffId) return null;
  const user = state.users.find((u) => u.staffId === staffId);
  return user ? { user, token } : null;
}

function canViewRoom(user, room) {
  if (user.role === 'inspector') return true;
  return room.assignedStaffId === user.staffId;
}

function allowedActionsFor(user, room) {
  if (user.role === 'inspector') {
    return room.status === 'Ready' ? ['Inspected'] : [];
  }
  if (room.assignedStaffId !== user.staffId) return [];
  if (room.status === 'Pending') return ['Cleaning'];
  if (room.status === 'Cleaning') return ['Ready'];
  return [];
}

function serializeRoom(user, room) {
  const roomIssues = state.issues
    .filter((i) => i.roomId === room.roomId)
    .sort((a, b) => (a.createdAt < b.createdAt ? 1 : -1));
  return {
    ...room,
    allowedNextStatuses: allowedActionsFor(user, room),
    issueCount: roomIssues.length,
    issues: roomIssues,
  };
}

function recordEvent(type, details) {
  const event = {
    eventId: `EVT-${String(state.events.length + 1).padStart(4, '0')}`,
    type,
    timestamp: new Date().toISOString(),
    ...details,
  };
  state.events.push(event);
  return event;
}

function checkFaultInjection(res, isStatusPatch = false) {
  if (state.fault.force401Next) {
    state.fault.force401Next = false;
    sendJson(res, 401, {
      error: 'UNAUTHORIZED',
      message: 'Simulated 401: session expired or unauthorized.',
    });
    return true;
  }
  if (state.fault.networkFailRemaining > 0) {
    state.fault.networkFailRemaining -= 1;
    sendJson(res, 503, {
      error: 'TRANSIENT_NETWORK_ERROR',
      message: 'Simulated temporary server/network failure. Safe to retry with the same actionId.',
      remainingFailures: state.fault.networkFailRemaining,
    });
    return true;
  }
  if (isStatusPatch && state.fault.force409Next) {
    state.fault.force409Next = false;
    sendJson(res, 409, {
      error: 'VERSION_CONFLICT',
      message: 'Simulated 409: room version changed on the server.',
    });
    return true;
  }
  return false;
}

async function handleRequest(req, res) {
  const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
  const method = req.method || 'GET';
  const pathname = url.pathname;

  if (method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, PATCH, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Action-Id',
    });
    res.end();
    return;
  }

  try {
    // Health
    if (method === 'GET' && pathname === '/health') {
      return sendJson(res, 200, {
        status: 'ok',
        rooms: state.rooms.length,
        issues: state.issues.length,
        events: state.events.length,
        fault: state.fault,
      });
    }

    // Auth: login
    if (method === 'POST' && pathname === '/auth/login') {
      const body = await readBody(req);
      const username = String(body.username || '').trim().toLowerCase();
      const password = String(body.password || '');
      const user = state.users.find(
        (u) => u.username.toLowerCase() === username && u.password === password
      );
      if (!user) {
        return sendJson(res, 401, {
          error: 'INVALID_CREDENTIALS',
          message: 'Invalid username or password.',
        });
      }
      const token = `tok_${crypto.randomBytes(16).toString('hex')}`;
      state.sessions.set(token, user.staffId);
      recordEvent('LOGIN', { staffId: user.staffId, role: user.role });
      return sendJson(res, 200, {
        token,
        user: publicUser(user),
      });
    }

    // Auth: logout
    if (method === 'POST' && pathname === '/auth/logout') {
      const auth = requireAuth(req);
      if (auth) {
        state.sessions.delete(auth.token);
        recordEvent('LOGOUT', { staffId: auth.user.staffId });
      }
      return sendJson(res, 200, { ok: true });
    }

    // Fixture endpoints (for reproducible demos & automated tests)
    if (method === 'GET' && pathname === '/__fixture/state') {
      return sendJson(res, 200, {
        rooms: state.rooms,
        issues: state.issues,
        events: state.events,
        processedActionIds: Array.from(state.processedActions.keys()),
        fault: state.fault,
        activeSessions: state.sessions.size,
      });
    }

    if (method === 'POST' && pathname === '/__fixture/reset') {
      state = createState();
      return sendJson(res, 200, {
        ok: true,
        message: 'Fixture state reset to deterministic seed data.',
        rooms: state.rooms.length,
        issues: state.issues.length,
      });
    }

    if (method === 'POST' && pathname === '/__fixture/fault') {
      const body = await readBody(req);
      if (typeof body.networkFailRemaining === 'number') {
        state.fault.networkFailRemaining = Math.max(0, Math.floor(body.networkFailRemaining));
      }
      if (typeof body.force401Next === 'boolean') {
        state.fault.force401Next = body.force401Next;
      }
      if (typeof body.force409Next === 'boolean') {
        state.fault.force409Next = body.force409Next;
      }
      return sendJson(res, 200, { ok: true, fault: state.fault });
    }

    if (method === 'POST' && pathname === '/__fixture/bump-version') {
      const body = await readBody(req);
      const roomId = String(body.roomId || '');
      const room = state.rooms.find((r) => r.roomId === roomId);
      if (!room) {
        return sendJson(res, 404, { error: 'ROOM_NOT_FOUND', message: `Room ${roomId} not found.` });
      }
      room.version += 1;
      if (body.status && ['Pending', 'Cleaning', 'Ready', 'Inspected'].includes(body.status)) {
        room.status = body.status;
      }
      room.updatedAt = new Date().toISOString();
      room.updatedBy = body.updatedBy || 'supervisor-fixture';
      if (body.notes) room.notes = String(body.notes);
      recordEvent('FIXTURE_VERSION_BUMP', {
        roomId: room.roomId,
        newVersion: room.version,
        status: room.status,
      });
      return sendJson(res, 200, { ok: true, room });
    }

    // Protected endpoints below
    const auth = requireAuth(req);
    if (!auth) {
      return sendJson(res, 401, {
        error: 'UNAUTHORIZED',
        message: 'Authentication required. Please log in.',
      });
    }

    // GET /me/rooms
    if (method === 'GET' && pathname === '/me/rooms') {
      if (checkFaultInjection(res, false)) return;
      const rooms = state.rooms
        .filter((r) => canViewRoom(auth.user, r))
        .map((r) => serializeRoom(auth.user, r));
      return sendJson(res, 200, {
        staffId: auth.user.staffId,
        role: auth.user.role,
        fetchedAt: new Date().toISOString(),
        rooms,
      });
    }

    // GET /rooms/:id
    const roomDetailMatch = pathname.match(/^\/rooms\/([^/]+)$/);
    if (method === 'GET' && roomDetailMatch) {
      if (checkFaultInjection(res, false)) return;
      const roomId = decodeURIComponent(roomDetailMatch[1]);
      const room = state.rooms.find((r) => r.roomId === roomId);
      if (!room) {
        return sendJson(res, 404, { error: 'ROOM_NOT_FOUND', message: `Room ${roomId} not found.` });
      }
      if (!canViewRoom(auth.user, room)) {
        return sendJson(res, 403, {
          error: 'FORBIDDEN',
          message: 'You are not authorized to view another staff member’s room.',
        });
      }
      return sendJson(res, 200, { room: serializeRoom(auth.user, room) });
    }

    // PATCH /rooms/:id/status
    const roomStatusMatch = pathname.match(/^\/rooms\/([^/]+)\/status$/);
    if (method === 'PATCH' && roomStatusMatch) {
      if (checkFaultInjection(res, true)) return;
      const roomId = decodeURIComponent(roomStatusMatch[1]);
      const body = await readBody(req);
      const actionId = String(body.actionId || req.headers['x-action-id'] || '').trim();
      const targetStatus = String(body.status || '').trim();
      const expectedVersion = Number(body.version);

      if (!actionId) {
        return sendJson(res, 400, {
          error: 'MISSING_ACTION_ID',
          message: 'actionId is required for idempotent status updates.',
        });
      }

      // Idempotency check BEFORE version check so retries never duplicate or self-conflict
      if (state.processedActions.has(actionId)) {
        const cached = state.processedActions.get(actionId);
        return sendJson(res, 200, { ...cached, idempotentReplay: true });
      }

      const room = state.rooms.find((r) => r.roomId === roomId);
      if (!room) {
        return sendJson(res, 404, { error: 'ROOM_NOT_FOUND', message: `Room ${roomId} not found.` });
      }
      if (!canViewRoom(auth.user, room)) {
        return sendJson(res, 403, {
          error: 'FORBIDDEN',
          message: 'You cannot update a room assigned to another staff member.',
        });
      }

      // Enforce version concurrency control (409 Conflict)
      if (!Number.isInteger(expectedVersion) || expectedVersion !== room.version) {
        recordEvent('STATUS_CONFLICT', {
          actionId,
          roomId,
          staffId: auth.user.staffId,
          expectedVersion,
          currentVersion: room.version,
          requestedStatus: targetStatus,
        });
        return sendJson(res, 409, {
          error: 'VERSION_CONFLICT',
          message: `Room ${roomId} has a newer server version (expected v${expectedVersion}, server is v${room.version}). Refresh and review before retrying.`,
          serverRoom: serializeRoom(auth.user, room),
        });
      }

      // Role-based transition rules
      const allowed = allowedActionsFor(auth.user, room);
      if (!allowed.includes(targetStatus)) {
        if (targetStatus === 'Inspected' && auth.user.role !== 'inspector') {
          return sendJson(res, 403, {
            error: 'INSPECTOR_REQUIRED',
            message: 'Only an authorized inspector can mark a room Inspected.',
          });
        }
        return sendJson(res, 400, {
          error: 'INVALID_TRANSITION',
          message: `Transition from ${room.status} to ${targetStatus} is not allowed. Valid next: ${(ALLOWED_TRANSITIONS[room.status] || []).join(', ') || 'none'}.`,
        });
      }

      room.status = targetStatus;
      room.version += 1;
      room.updatedAt = new Date().toISOString();
      room.updatedBy = auth.user.staffId;

      const event = recordEvent('ROOM_STATUS_UPDATED', {
        actionId,
        roomId: room.roomId,
        staffId: auth.user.staffId,
        status: room.status,
        version: room.version,
      });

      const response = {
        ok: true,
        actionId,
        eventId: event.eventId,
        confirmedAt: event.timestamp,
        room: serializeRoom(auth.user, room),
      };
      state.processedActions.set(actionId, response);
      return sendJson(res, 200, response);
    }

    // GET /issues
    if (method === 'GET' && pathname === '/issues') {
      if (checkFaultInjection(res, false)) return;
      const visibleRoomIds = new Set(
        state.rooms.filter((r) => canViewRoom(auth.user, r)).map((r) => r.roomId)
      );
      const issues = state.issues.filter((i) => visibleRoomIds.has(i.roomId));
      return sendJson(res, 200, { issues });
    }

    // POST /issues
    if (method === 'POST' && pathname === '/issues') {
      if (checkFaultInjection(res, false)) return;
      const body = await readBody(req);
      const actionId = String(body.actionId || req.headers['x-action-id'] || '').trim();
      const roomId = String(body.roomId || '').trim();
      const category = String(body.category || '').trim();
      const notes = String(body.notes || '').trim();
      const attachment = body.attachment || null;

      if (!actionId) {
        return sendJson(res, 400, {
          error: 'MISSING_ACTION_ID',
          message: 'actionId is required for idempotent issue reporting.',
        });
      }

      // Idempotent replay
      if (state.processedActions.has(actionId)) {
        const cached = state.processedActions.get(actionId);
        return sendJson(res, 200, { ...cached, idempotentReplay: true });
      }

      const room = state.rooms.find((r) => r.roomId === roomId);
      if (!room) {
        return sendJson(res, 404, { error: 'ROOM_NOT_FOUND', message: `Room ${roomId} not found.` });
      }
      if (!canViewRoom(auth.user, room)) {
        return sendJson(res, 403, {
          error: 'FORBIDDEN',
          message: 'You cannot report an issue for an unassigned room.',
        });
      }
      if (!VALID_ISSUE_CATEGORIES.includes(category)) {
        return sendJson(res, 400, {
          error: 'INVALID_CATEGORY',
          message: `Category must be one of: ${VALID_ISSUE_CATEGORIES.join(', ')}`,
        });
      }
      if (notes.length < 5) {
        return sendJson(res, 400, {
          error: 'INVALID_NOTES',
          message: 'Issue notes must be at least 5 characters.',
        });
      }
      if (attachment) {
        const mimeType = String(attachment.mimeType || '').toLowerCase();
        const sizeBytes = Number(attachment.sizeBytes || 0);
        if (!ALLOWED_MIME_TYPES.includes(mimeType)) {
          return sendJson(res, 400, {
            error: 'INVALID_ATTACHMENT_TYPE',
            message: `Unsupported attachment type "${mimeType}". Allowed: JPEG, PNG, WebP.`,
          });
        }
        if (!Number.isFinite(sizeBytes) || sizeBytes <= 0 || sizeBytes > MAX_ATTACHMENT_BYTES) {
          return sendJson(res, 400, {
            error: 'INVALID_ATTACHMENT_SIZE',
            message: `Attachment size must be between 1 byte and 5 MB.`,
          });
        }
      }

      const issueRef = `ISS-2026-${String(state.issueSequence++).padStart(4, '0')}`;
      const now = new Date().toISOString();
      const issue = {
        issueRef,
        actionId,
        roomId,
        staffId: auth.user.staffId,
        category,
        notes,
        attachment: attachment
          ? {
              fileName: String(attachment.fileName || 'synthetic_photo.jpg'),
              mimeType: String(attachment.mimeType).toLowerCase(),
              sizeBytes: Number(attachment.sizeBytes),
              synthetic: Boolean(attachment.synthetic !== false),
            }
          : null,
        status: 'Confirmed',
        createdAt: String(body.createdAt || now),
        confirmedAt: now,
      };
      state.issues.push(issue);

      const event = recordEvent('ISSUE_CREATED', {
        actionId,
        issueRef,
        roomId,
        staffId: auth.user.staffId,
        category,
        hasAttachment: Boolean(issue.attachment),
      });

      const response = {
        ok: true,
        actionId,
        eventId: event.eventId,
        issueRef,
        confirmedAt: now,
        issue,
      };
      state.processedActions.set(actionId, response);
      return sendJson(res, 201, response);
    }

    sendJson(res, 404, { error: 'NOT_FOUND', message: `No route for ${method} ${pathname}` });
  } catch (err) {
    sendJson(res, err.statusCode || 500, {
      error: 'SERVER_ERROR',
      message: err.message || 'Internal server error',
    });
  }
}

const server = http.createServer(handleRequest);
if (require.main === module) {
  server.listen(PORT, HOST, () => {
    console.log(`[Mock API] Hospitality Housekeeping server listening on http://${HOST}:${PORT}`);
    console.log('[Mock API] Sample accounts: maria.santos / david.chen / elena.ross (password: password123)');
  });
}

module.exports = { server, createState };
