import 'dart:async';

import '../models/models.dart';
import 'housekeeping_api.dart';

/// In-process fixture implementation of [HousekeepingApi] matching the exact
/// same rules, version concurrency, idempotency, and fault injection as
/// `mock_api/server.js`.
///
/// Used for:
///  - Automated unit/widget tests
///  - Standalone APK demonstration when the external Node.js server isn't started
class EmbeddedMockApi implements HousekeepingApi {
  final Duration latency;

  final List<_SeedUser> _users = const [
    _SeedUser(
      staffId: 'staff-maria',
      username: 'maria.santos',
      password: 'password123',
      name: 'Maria Santos',
      role: UserRole.housekeeper,
      shift: 'Morning (07:00–15:00)',
    ),
    _SeedUser(
      staffId: 'staff-david',
      username: 'david.chen',
      password: 'password123',
      name: 'David Chen',
      role: UserRole.housekeeper,
      shift: 'Morning (07:00–15:00)',
    ),
    _SeedUser(
      staffId: 'inspector-elena',
      username: 'elena.ross',
      password: 'password123',
      name: 'Elena Ross',
      role: UserRole.inspector,
      shift: 'Day (08:00–16:00)',
    ),
  ];

  late List<RoomAssignment> _rooms;
  late List<IssueReport> _issues;
  final Map<String, String> _sessions = {};
  final Map<String, Object> _processedActions = {};
  final List<Map<String, dynamic>> serverEvents = [];

  int _issueSeq = 2;
  int _networkFailRemaining = 0;
  bool _force401Next = false;
  bool _force409Next = false;

  EmbeddedMockApi({this.latency = const Duration(milliseconds: 120)}) {
    _seed();
  }

  @override
  String get modeLabel => 'Embedded Fixture API';

  int get confirmedStatusEventCount =>
      serverEvents.where((e) => e['type'] == 'ROOM_STATUS_UPDATED').length;

  int get confirmedIssueEventCount =>
      serverEvents.where((e) => e['type'] == 'ISSUE_CREATED').length;

  void _seed() {
    _sessions.clear();
    _processedActions.clear();
    serverEvents.clear();
    _issueSeq = 2;
    _networkFailRemaining = 0;
    _force401Next = false;
    _force409Next = false;

    _issues = [
      IssueReport(
        issueRef: 'ISS-2026-0001',
        actionId: 'seed-issue-1',
        roomId: '204',
        staffId: 'staff-maria',
        category: 'Plumbing',
        notes: 'Slow drain observed in master shower during pre-check.',
        syncState: SyncState.confirmed,
        createdAt: DateTime.parse('2026-12-21T10:18:00Z'),
        confirmedAt: DateTime.parse('2026-12-21T10:18:00Z'),
      ),
    ];

    _rooms = [
      RoomAssignment(
        roomId: '101',
        floor: 1,
        type: 'Deluxe King',
        priority: RoomPriority.high,
        status: RoomStatus.pending,
        version: 1,
        assignedStaffId: 'staff-maria',
        checkoutAt: DateTime.parse('2026-12-21T09:30:00Z'),
        updatedAt: DateTime.parse('2026-12-21T09:35:00Z'),
        updatedBy: 'system',
        notes: 'VIP early check-in requested for 13:00.',
        allowedNextStatuses: const [RoomStatus.cleaning],
      ),
      RoomAssignment(
        roomId: '204',
        floor: 2,
        type: 'Executive Suite',
        priority: RoomPriority.urgent,
        status: RoomStatus.cleaning,
        version: 2,
        assignedStaffId: 'staff-maria',
        checkoutAt: DateTime.parse('2026-12-21T08:45:00Z'),
        updatedAt: DateTime.parse('2026-12-21T10:15:00Z'),
        updatedBy: 'staff-maria',
        notes: 'Deep clean bathroom and restock minibar.',
        allowedNextStatuses: const [RoomStatus.ready],
      ),
      RoomAssignment(
        roomId: '305',
        floor: 3,
        type: 'Standard Twin',
        priority: RoomPriority.normal,
        status: RoomStatus.ready,
        version: 3,
        assignedStaffId: 'staff-maria',
        checkoutAt: DateTime.parse('2026-12-21T08:00:00Z'),
        updatedAt: DateTime.parse('2026-12-21T10:50:00Z'),
        updatedBy: 'staff-maria',
        notes: 'Ready for supervisor inspection.',
        allowedNextStatuses: const [],
      ),
      RoomAssignment(
        roomId: '412',
        floor: 4,
        type: 'Corner King',
        priority: RoomPriority.high,
        status: RoomStatus.pending,
        version: 1,
        assignedStaffId: 'staff-david',
        checkoutAt: DateTime.parse('2026-12-21T10:00:00Z'),
        updatedAt: DateTime.parse('2026-12-21T10:05:00Z'),
        updatedBy: 'system',
        notes: 'Replace pillowcases and check coffee maker.',
        allowedNextStatuses: const [RoomStatus.cleaning],
      ),
      RoomAssignment(
        roomId: '508',
        floor: 5,
        type: 'Standard Queen',
        priority: RoomPriority.low,
        status: RoomStatus.inspected,
        version: 4,
        assignedStaffId: 'staff-david',
        checkoutAt: DateTime.parse('2026-12-21T07:30:00Z'),
        updatedAt: DateTime.parse('2026-12-21T11:00:00Z'),
        updatedBy: 'inspector-elena',
        notes: 'Passed final inspection.',
        allowedNextStatuses: const [],
      ),
    ];
  }

  Future<void> _delay() async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
  }

  _SeedUser _requireAuth(String token) {
    final staffId = _sessions[token];
    if (staffId == null) {
      throw const ApiException(
        statusCode: 401,
        code: 'UNAUTHORIZED',
        message: 'Session expired or unauthorized. Please sign in again.',
      );
    }
    return _users.firstWhere((u) => u.staffId == staffId);
  }

  void _checkFault({bool isStatusPatch = false}) {
    if (_force401Next) {
      _force401Next = false;
      throw const ApiException(
        statusCode: 401,
        code: 'UNAUTHORIZED',
        message: 'Simulated 401: session expired or unauthorized.',
      );
    }
    if (_networkFailRemaining > 0) {
      _networkFailRemaining -= 1;
      throw const ApiException(
        statusCode: 503,
        code: 'TRANSIENT_NETWORK_ERROR',
        message: 'Simulated temporary network failure. Safe to retry with same actionId.',
      );
    }
    if (isStatusPatch && _force409Next) {
      _force409Next = false;
      throw const ApiException(
        statusCode: 409,
        code: 'VERSION_CONFLICT',
        message: 'Simulated 409: room version changed on the server.',
      );
    }
  }

  bool _canView(_SeedUser user, RoomAssignment room) =>
      user.role == UserRole.inspector || room.assignedStaffId == user.staffId;

  List<RoomStatus> _allowedActions(_SeedUser user, RoomAssignment room) {
    if (user.role == UserRole.inspector) {
      return room.status == RoomStatus.ready ? const [RoomStatus.inspected] : const [];
    }
    if (room.assignedStaffId != user.staffId) return const [];
    if (room.status == RoomStatus.pending) return const [RoomStatus.cleaning];
    if (room.status == RoomStatus.cleaning) return const [RoomStatus.ready];
    return const [];
  }

  RoomAssignment _serialize(_SeedUser user, RoomAssignment room) {
    final roomIssues = _issues.where((i) => i.roomId == room.roomId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return room.copyWith(
      allowedNextStatuses: _allowedActions(user, room),
      issues: roomIssues,
    );
  }

  @override
  Future<bool> pingHealth() async => true;

  @override
  Future<AuthSession> login({required String username, required String password}) async {
    await _delay();
    final match = _users.cast<_SeedUser?>().firstWhere(
          (u) => u!.username.toLowerCase() == username.trim().toLowerCase() && u.password == password,
          orElse: () => null,
        );
    if (match == null) {
      throw const ApiException(
        statusCode: 401,
        code: 'INVALID_CREDENTIALS',
        message: 'Invalid username or password.',
      );
    }
    final token = 'emb_${match.staffId}_${DateTime.now().microsecondsSinceEpoch}';
    _sessions[token] = match.staffId;
    return AuthSession(
      token: token,
      user: StaffUser(
        staffId: match.staffId,
        username: match.username,
        name: match.name,
        role: match.role,
        shift: match.shift,
      ),
    );
  }

  @override
  Future<void> logout({required String token}) async {
    await _delay();
    _sessions.remove(token);
  }

  @override
  Future<List<RoomAssignment>> getMyRooms({required String token}) async {
    await _delay();
    final user = _requireAuth(token);
    _checkFault();
    return _rooms.where((r) => _canView(user, r)).map((r) => _serialize(user, r)).toList();
  }

  @override
  Future<RoomAssignment> getRoom({required String token, required String roomId}) async {
    await _delay();
    final user = _requireAuth(token);
    _checkFault();
    final room = _rooms.firstWhere(
      (r) => r.roomId == roomId,
      orElse: () => throw ApiException(statusCode: 404, code: 'ROOM_NOT_FOUND', message: 'Room $roomId not found.'),
    );
    if (!_canView(user, room)) {
      throw const ApiException(
        statusCode: 403,
        code: 'FORBIDDEN',
        message: 'You are not authorized to view another staff member’s room.',
      );
    }
    return _serialize(user, room);
  }

  @override
  Future<StatusUpdateResult> updateRoomStatus({
    required String token,
    required String roomId,
    required RoomStatus targetStatus,
    required int expectedVersion,
    required String actionId,
  }) async {
    await _delay();
    final user = _requireAuth(token);
    _checkFault(isStatusPatch: true);

    final cached = _processedActions[actionId];
    if (cached is StatusUpdateResult) {
      return StatusUpdateResult(
        actionId: cached.actionId,
        eventId: cached.eventId,
        confirmedAt: cached.confirmedAt,
        room: cached.room,
        idempotentReplay: true,
      );
    }

    final idx = _rooms.indexWhere((r) => r.roomId == roomId);
    if (idx < 0) {
      throw ApiException(statusCode: 404, code: 'ROOM_NOT_FOUND', message: 'Room $roomId not found.');
    }
    final room = _rooms[idx];
    if (!_canView(user, room)) {
      throw const ApiException(
        statusCode: 403,
        code: 'FORBIDDEN',
        message: 'Cannot update an unassigned room.',
      );
    }

    if (expectedVersion != room.version) {
      throw ApiException(
        statusCode: 409,
        code: 'VERSION_CONFLICT',
        message:
            'Room $roomId has a newer server version (expected v$expectedVersion, server is v${room.version}). Refresh and review before retrying.',
        serverRoom: _serialize(user, room),
      );
    }

    final allowed = _allowedActions(user, room);
    if (!allowed.contains(targetStatus)) {
      if (targetStatus == RoomStatus.inspected && user.role != UserRole.inspector) {
        throw const ApiException(
          statusCode: 403,
          code: 'INSPECTOR_REQUIRED',
          message: 'Only an authorized inspector can mark a room Inspected.',
        );
      }
      throw ApiException(
        statusCode: 400,
        code: 'INVALID_TRANSITION',
        message: 'Transition ${room.status.label} → ${targetStatus.label} is not allowed.',
      );
    }

    final now = DateTime.now().toUtc();
    final updated = room.copyWith(
      status: targetStatus,
      version: room.version + 1,
      updatedAt: now,
      updatedBy: user.staffId,
    );
    _rooms[idx] = updated;

    final eventId = 'EVT-${(serverEvents.length + 1).toString().padLeft(4, '0')}';
    serverEvents.add({
      'eventId': eventId,
      'type': 'ROOM_STATUS_UPDATED',
      'actionId': actionId,
      'roomId': roomId,
      'status': targetStatus.apiValue,
      'version': updated.version,
    });

    final result = StatusUpdateResult(
      actionId: actionId,
      eventId: eventId,
      confirmedAt: now,
      room: _serialize(user, updated),
    );
    _processedActions[actionId] = result;
    return result;
  }

  @override
  Future<IssueCreateResult> createIssue({
    required String token,
    required String roomId,
    required String category,
    required String notes,
    required String actionId,
    required DateTime createdAt,
    IssueAttachment? attachment,
  }) async {
    await _delay();
    final user = _requireAuth(token);
    _checkFault();

    final cached = _processedActions[actionId];
    if (cached is IssueCreateResult) {
      return IssueCreateResult(
        actionId: cached.actionId,
        eventId: cached.eventId,
        issueRef: cached.issueRef,
        confirmedAt: cached.confirmedAt,
        issue: cached.issue,
        idempotentReplay: true,
      );
    }

    final room = _rooms.firstWhere(
      (r) => r.roomId == roomId,
      orElse: () => throw ApiException(statusCode: 404, code: 'ROOM_NOT_FOUND', message: 'Room $roomId not found.'),
    );
    if (!_canView(user, room)) {
      throw const ApiException(
        statusCode: 403,
        code: 'FORBIDDEN',
        message: 'Cannot report an issue for an unassigned room.',
      );
    }
    if (notes.trim().length < 5) {
      throw const ApiException(
        statusCode: 400,
        code: 'INVALID_NOTES',
        message: 'Issue notes must be at least 5 characters.',
      );
    }

    final now = DateTime.now().toUtc();
    final issueRef = 'ISS-2026-${(_issueSeq++).toString().padLeft(4, '0')}';
    final issue = IssueReport(
      issueRef: issueRef,
      actionId: actionId,
      roomId: roomId,
      staffId: user.staffId,
      category: category,
      notes: notes.trim(),
      attachment: attachment,
      syncState: SyncState.confirmed,
      createdAt: createdAt,
      confirmedAt: now,
    );
    _issues.add(issue);

    final eventId = 'EVT-${(serverEvents.length + 1).toString().padLeft(4, '0')}';
    serverEvents.add({
      'eventId': eventId,
      'type': 'ISSUE_CREATED',
      'actionId': actionId,
      'issueRef': issueRef,
      'roomId': roomId,
    });

    final result = IssueCreateResult(
      actionId: actionId,
      eventId: eventId,
      issueRef: issueRef,
      confirmedAt: now,
      issue: issue,
    );
    _processedActions[actionId] = result;
    return result;
  }

  @override
  Future<void> resetFixtures() async {
    _seed();
  }

  @override
  Future<void> simulateServerVersionBump({required String roomId, RoomStatus? status}) async {
    final idx = _rooms.indexWhere((r) => r.roomId == roomId);
    if (idx < 0) return;
    final room = _rooms[idx];
    _rooms[idx] = room.copyWith(
      version: room.version + 1,
      status: status ?? room.status,
      updatedAt: DateTime.now().toUtc(),
      updatedBy: 'supervisor-fixture',
    );
    serverEvents.add({
      'type': 'FIXTURE_VERSION_BUMP',
      'roomId': roomId,
      'newVersion': _rooms[idx].version,
      'status': _rooms[idx].status.apiValue,
    });
  }

  @override
  Future<void> injectFault({int? networkFailRemaining, bool? force401Next, bool? force409Next}) async {
    if (networkFailRemaining != null) _networkFailRemaining = networkFailRemaining;
    if (force401Next != null) _force401Next = force401Next;
    if (force409Next != null) _force409Next = force409Next;
  }
}

class _SeedUser {
  final String staffId;
  final String username;
  final String password;
  final String name;
  final UserRole role;
  final String shift;

  const _SeedUser({
    required this.staffId,
    required this.username,
    required this.password,
    required this.name,
    required this.role,
    required this.shift,
  });
}
