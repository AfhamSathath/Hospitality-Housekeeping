import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../services/embedded_mock_api.dart';
import '../services/housekeeping_api.dart';
import '../services/http_housekeeping_api.dart';
import '../services/local_store.dart';
import '../services/photo_permission_service.dart';

class AppController extends ChangeNotifier {
  static const _uuid = Uuid();

  final LocalStore store;
  final PhotoPermissionService photoService;
  final bool enableRealtimePolling;
  HousekeepingApi _api;
  Timer? _realtimeTimer;
  bool _pollInFlight = false;

  AuthSession? _session;
  List<RoomAssignment> _rooms = [];
  List<QueueItem> _queue = [];

  bool _useLiveApi;
  String _apiBaseUrl;
  bool _isOnline = true;
  bool _isLoading = false;
  bool _isSyncing = false;
  String? _errorBanner;
  String? _infoBanner;
  DateTime? _lastSyncedAt;

  // Filters
  RoomStatus? _statusFilter;
  RoomPriority? _priorityFilter;
  String _searchQuery = '';

  AppController({
    required this.store,
    required HousekeepingApi api,
    PhotoPermissionService? photoService,
    this.enableRealtimePolling = true,
  })  : _api = api,
        _useLiveApi = store.useLiveApi,
        _apiBaseUrl = store.apiBaseUrl,
        photoService = photoService ?? PhotoPermissionService();

  @override
  void dispose() {
    _stopRealtimePolling();
    super.dispose();
  }

  void _startRealtimePolling() {
    if (!enableRealtimePolling || _realtimeTimer != null) return;
    _realtimeTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _runRealtimeTick();
    });
  }

  void _stopRealtimePolling() {
    _realtimeTimer?.cancel();
    _realtimeTimer = null;
  }

  Future<void> _runRealtimeTick() async {
    if (_session == null || _pollInFlight || _isSyncing) return;
    _pollInFlight = true;
    try {
      final reachable = await _api.pingHealth();
      if (!reachable) {
        if (_isOnline) {
          _isOnline = false;
          notifyListeners();
        }
        return;
      }

      final reconnected = !_isOnline;
      if (reconnected) {
        _isOnline = true;
        _infoBanner = 'Reconnected to server.';
        notifyListeners();
      }

      if (pendingQueueCount > 0) {
        await syncQueue();
      }
      await refreshRooms(silent: true);
    } finally {
      _pollInFlight = false;
    }
  }

  // --- Getters ---
  HousekeepingApi get api => _api;
  AuthSession? get session => _session;
  StaffUser? get currentUser => _session?.user;
  bool get isAuthenticated => _session != null;
  bool get useLiveApi => _useLiveApi;
  String get apiBaseUrl => _apiBaseUrl;
  bool get isOnline => _isOnline;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  String? get errorBanner => _errorBanner;
  String? get infoBanner => _infoBanner;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  RoomStatus? get statusFilter => _statusFilter;
  RoomPriority? get priorityFilter => _priorityFilter;
  String get searchQuery => _searchQuery;

  List<RoomAssignment> get allRooms => List.unmodifiable(_rooms);
  List<QueueItem> get queueItems => List.unmodifiable(_queue);

  int get pendingQueueCount => _queue.where((q) => q.isPending).length;
  int get conflictCount => _queue.where((q) => q.syncState == SyncState.conflict).length;
  int get failedCount => _queue.where((q) => q.syncState == SyncState.failed).length;
  int get attentionCount => pendingQueueCount + conflictCount + failedCount;

  // Progress counters (based on confirmed server room statuses)
  int get totalRooms => _rooms.length;
  int get pendingCount => _rooms.where((r) => r.status == RoomStatus.pending).length;
  int get cleaningCount => _rooms.where((r) => r.status == RoomStatus.cleaning).length;
  int get readyCount => _rooms.where((r) => r.status == RoomStatus.ready).length;
  int get inspectedCount => _rooms.where((r) => r.status == RoomStatus.inspected).length;
  double get completionFraction =>
      _rooms.isEmpty ? 0 : (readyCount + inspectedCount) / _rooms.length;

  List<RoomAssignment> get filteredRooms {
    final q = _searchQuery.trim().toLowerCase();
    final list = _rooms.where((room) {
      if (_statusFilter != null && room.status != _statusFilter) return false;
      if (_priorityFilter != null && room.priority != _priorityFilter) return false;
      if (q.isNotEmpty) {
        final hay = '${room.roomId} ${room.type} ${room.notes}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    list.sort((a, b) {
      final prio = a.priority.sortOrder.compareTo(b.priority.sortOrder);
      if (prio != 0) return prio;
      return a.roomId.compareTo(b.roomId);
    });
    return list;
  }

  RoomAssignment? findRoom(String roomId) {
    try {
      return _rooms.firstWhere((r) => r.roomId == roomId);
    } catch (_) {
      return null;
    }
  }

  List<QueueItem> queueForRoom(String roomId) =>
      _queue.where((q) => q.roomId == roomId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  QueueItem? pendingStatusUpdateFor(String roomId) {
    try {
      return _queue.firstWhere(
        (q) =>
            q.roomId == roomId &&
            q.type == QueueActionType.statusUpdate &&
            (q.isPending || q.syncState == SyncState.conflict),
      );
    } catch (_) {
      return null;
    }
  }

  void clearBanners() {
    _errorBanner = null;
    _infoBanner = null;
    notifyListeners();
  }

  // --- Initialization / Restart recovery ---
  Future<void> initialize() async {
    final savedSession = store.loadSession();
    if (savedSession != null) {
      _session = savedSession;
      final staffId = savedSession.user.staffId;
      _rooms = store.loadRooms(staffId);
      _queue = store.loadQueue(staffId);
      _lastSyncedAt = store.loadLastSync(staffId);
      notifyListeners();

      if (_isOnline) {
        await refreshRooms();
      }
      _startRealtimePolling();
    }
  }

  // --- API Mode Configuration ---
  Future<void> configureApi({required bool useLiveApi, required String baseUrl}) async {
    _useLiveApi = useLiveApi;
    _apiBaseUrl = baseUrl.trim().isEmpty ? 'http://10.0.2.2:3000' : baseUrl.trim();
    await store.setUseLiveApi(_useLiveApi);
    await store.setApiBaseUrl(_apiBaseUrl);
    _api = _useLiveApi ? HttpHousekeepingApi(baseUrl: _apiBaseUrl) : EmbeddedMockApi();
    _infoBanner = 'Switched API mode to ${_api.modeLabel}.';
    notifyListeners();
  }

  // --- Filters ---
  void setStatusFilter(RoomStatus? status) {
    _statusFilter = status;
    notifyListeners();
  }

  void setPriorityFilter(RoomPriority? priority) {
    _priorityFilter = priority;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void resetFilters() {
    _statusFilter = null;
    _priorityFilter = null;
    _searchQuery = '';
    notifyListeners();
  }

  // --- Auth ---
  Future<bool> login({required String username, required String password}) async {
    _isLoading = true;
    _errorBanner = null;
    _infoBanner = null;
    notifyListeners();

    try {
      final session = await _api.login(username: username, password: password);
      _session = session;
      await store.saveSession(session);

      // Strictly scope loaded cache & queue to the newly logged-in user
      final staffId = session.user.staffId;
      _rooms = store.loadRooms(staffId);
      _queue = store.loadQueue(staffId);
      _lastSyncedAt = store.loadLastSync(staffId);
      resetFilters();

      _isLoading = false;
      notifyListeners();

      if (_isOnline) {
        await refreshRooms();
      }
      _startRealtimePolling();
      return true;
    } on ApiException catch (e) {
      _errorBanner = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Logs out the active user and clears private cached room details & queue
  /// so no previous user's data can leak to the next staff account.
  Future<void> logout({bool clearQueuedActions = true}) async {
    _stopRealtimePolling();
    final prev = _session;
    if (prev != null) {
      await _api.logout(token: prev.token);
      await store.clearUserData(prev.user.staffId, clearQueue: clearQueuedActions);
    }
    _session = null;
    _rooms = [];
    _queue = [];
    _lastSyncedAt = null;
    _errorBanner = null;
    _infoBanner = null;
    resetFilters();
    photoService.resetPermission();
    notifyListeners();
  }

  // --- Room loading ---
  Future<void> refreshRooms({String? onlyRoomId, bool silent = false}) async {
    final session = _session;
    if (session == null) return;
    if (!_isOnline) {
      if (!silent) {
        _infoBanner = 'Offline: showing cached assignments.';
        notifyListeners();
      }
      return;
    }

    if (!silent) {
      _isLoading = true;
      _errorBanner = null;
      notifyListeners();
    }

    try {
      if (onlyRoomId != null) {
        final refreshed = await _api.getRoom(token: session.token, roomId: onlyRoomId);
        final idx = _rooms.indexWhere((r) => r.roomId == onlyRoomId);
        if (idx >= 0) {
          _rooms[idx] = refreshed;
        } else {
          _rooms.add(refreshed);
        }
      } else {
        _rooms = await _api.getMyRooms(token: session.token);
      }
      _lastSyncedAt = DateTime.now().toUtc();
      await store.saveRooms(session.user.staffId, _rooms);
      await store.saveLastSync(session.user.staffId, _lastSyncedAt!);
    } on ApiException catch (e) {
      if (e.isTransient) {
        _isOnline = false;
      }
      if (!silent) {
        _errorBanner = e.isUnauthorized
            ? 'Session expired (401). Please sign out and log back in.'
            : e.message;
      }
    } finally {
      if (!silent) {
        _isLoading = false;
      }
      notifyListeners();
    }
  }

  // --- Connectivity ---
  Future<void> setOnline(bool online) async {
    _isOnline = online;
    _infoBanner = online
        ? 'Back online. Ready to sync queued actions.'
        : 'Offline mode enabled. Actions will be queued locally.';
    notifyListeners();
    if (online && _session != null && pendingQueueCount > 0) {
      await syncQueue();
    }
  }

  // --- Queue helpers ---
  Future<void> _persistQueue() async {
    final staffId = _session?.user.staffId;
    if (staffId != null) {
      await store.saveQueue(staffId, _queue);
    }
  }

  /// Enqueues a room status transition with a stable UUID [actionId] and the
  /// room's currently known [expectedVersion]. Attempts immediate sync if online.
  Future<QueueItem> queueStatusUpdate({
    required RoomAssignment room,
    required RoomStatus targetStatus,
  }) async {
    final session = _session;
    if (session == null) {
      throw StateError('Cannot update room while logged out.');
    }

    final item = QueueItem(
      actionId: _uuid.v4(),
      type: QueueActionType.statusUpdate,
      roomId: room.roomId,
      actorStaffId: session.user.staffId,
      expectedVersion: room.version,
      createdAt: DateTime.now().toUtc(),
      payload: {'status': targetStatus.apiValue},
      syncState: SyncState.pendingSync,
    );

    _queue = [..._queue, item];
    await _persistQueue();
    _infoBanner = _isOnline
        ? 'Submitting status update…'
        : 'Queued locally (Pending Sync — not yet confirmed by server).';
    notifyListeners();

    if (_isOnline) {
      await syncQueue();
      return _queue.firstWhere((q) => q.actionId == item.actionId, orElse: () => item);
    }
    return item;
  }

  /// Enqueues a validated issue report with optional synthetic photo metadata.
  Future<QueueItem> queueIssueReport({
    required RoomAssignment room,
    required String category,
    required String notes,
    IssueAttachment? attachment,
  }) async {
    final session = _session;
    if (session == null) {
      throw StateError('Cannot submit issue while logged out.');
    }

    final item = QueueItem(
      actionId: _uuid.v4(),
      type: QueueActionType.createIssue,
      roomId: room.roomId,
      actorStaffId: session.user.staffId,
      expectedVersion: room.version,
      createdAt: DateTime.now().toUtc(),
      payload: {
        'category': category,
        'notes': notes.trim(),
        if (attachment != null) 'attachment': attachment.toJson(),
      },
      syncState: SyncState.pendingSync,
    );

    _queue = [..._queue, item];
    await _persistQueue();
    _infoBanner = _isOnline
        ? 'Sending issue report…'
        : 'Issue saved locally (Pending Sync — reference assigned after server confirmation).';
    notifyListeners();

    if (_isOnline) {
      await syncQueue();
      return _queue.firstWhere((q) => q.actionId == item.actionId, orElse: () => item);
    }
    return item;
  }

  /// Processes queued actions in FIFO order.
  /// - Retries transient errors (503 / timeout / network) with the SAME [actionId].
  /// - Stops affected action on 409 conflict without blind overwrite.
  /// - Halts sync on 401 unauthorized.
  Future<void> syncQueue() async {
    final session = _session;
    if (session == null || _isSyncing) return;
    if (!_isOnline) {
      _infoBanner = 'Cannot sync while offline. Queued actions remain safely stored.';
      notifyListeners();
      return;
    }

    _isSyncing = true;
    _errorBanner = null;
    notifyListeners();

    int confirmed = 0;
    int conflicts = 0;
    int retries = 0;

    final ordered = List<QueueItem>.from(_queue)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    for (final item in ordered) {
      if (item.syncState != SyncState.pendingSync && item.syncState != SyncState.retrying) {
        continue;
      }

      _replaceQueueItem(item.copyWith(syncState: SyncState.syncing, clearError: true));
      notifyListeners();

      try {
        if (item.type == QueueActionType.statusUpdate) {
          final target = RoomStatus.fromString(item.payload['status'] as String? ?? 'Pending');
          final result = await _api.updateRoomStatus(
            token: session.token,
            roomId: item.roomId,
            targetStatus: target,
            expectedVersion: item.expectedVersion,
            actionId: item.actionId,
          );
          _updateCachedRoom(result.room);
          _replaceQueueItem(
            item.copyWith(
              syncState: SyncState.confirmed,
              attempts: item.attempts + 1,
              serverEventId: result.eventId,
              confirmedAt: result.confirmedAt,
              clearError: true,
              clearConflict: true,
            ),
          );
          confirmed += 1;
        } else {
          final attachmentJson = item.payload['attachment'];
          final attachment = attachmentJson is Map<String, dynamic>
              ? IssueAttachment.fromJson(attachmentJson)
              : null;
          final result = await _api.createIssue(
            token: session.token,
            roomId: item.roomId,
            category: item.payload['category'] as String? ?? 'Other',
            notes: item.payload['notes'] as String? ?? '',
            actionId: item.actionId,
            createdAt: item.createdAt,
            attachment: attachment,
          );
          _attachConfirmedIssue(item.roomId, result.issue);
          _replaceQueueItem(
            item.copyWith(
              syncState: SyncState.confirmed,
              attempts: item.attempts + 1,
              serverEventId: result.eventId,
              issueRef: result.issueRef,
              confirmedAt: result.confirmedAt,
              clearError: true,
            ),
          );
          confirmed += 1;
        }
      } on ApiException catch (e) {
        if (e.isConflict) {
          conflicts += 1;
          RoomAssignment? latest = e.serverRoom;
          if (latest == null) {
            try {
              latest = await _api.getRoom(token: session.token, roomId: item.roomId);
            } catch (_) {}
          }
          _replaceQueueItem(
            item.copyWith(
              syncState: SyncState.conflict,
              attempts: item.attempts + 1,
              lastError: e.message,
              conflictServerRoom: latest,
            ),
          );
        } else if (e.isTransient) {
          retries += 1;
          if (e.statusCode == 0) {
            _isOnline = false;
          }
          _replaceQueueItem(
            item.copyWith(
              syncState: SyncState.retrying,
              attempts: item.attempts + 1,
              lastError: '${e.message} (Will retry with same actionId)',
            ),
          );
        } else if (e.isUnauthorized) {
          _replaceQueueItem(
            item.copyWith(
              syncState: SyncState.pendingSync,
              attempts: item.attempts + 1,
              lastError: 'Session expired (401). Sign in again to sync.',
            ),
          );
          _errorBanner = 'Session expired (401). Sync paused safely — queued actions preserved.';
          break;
        } else {
          _replaceQueueItem(
            item.copyWith(
              syncState: SyncState.failed,
              attempts: item.attempts + 1,
              lastError: e.message,
            ),
          );
        }
      }
      await _persistQueue();
    }

    if (_rooms.isNotEmpty) {
      await store.saveRooms(session.user.staffId, _rooms);
    }
    await _persistQueue();

    _isSyncing = false;
    if (conflicts > 0) {
      _errorBanner = '$conflicts action(s) stopped due to version conflict (409). Refresh & review required.';
    } else if (retries > 0) {
      _infoBanner = 'Synced $confirmed; $retries awaiting retry due to temporary network error.';
    } else if (confirmed > 0) {
      _infoBanner = 'Synced $confirmed action(s) with server confirmation.';
    }
    notifyListeners();
  }

  /// Resolves a conflicted queue item by refreshing the room from the server
  /// and discarding the stale local mutation (safe refresh, no blind overwrite).
  Future<void> acceptServerAndDiscardConflict(String actionId) async {
    final idx = _queue.indexWhere((q) => q.actionId == actionId);
    if (idx < 0) return;
    final item = _queue[idx];
    await refreshRooms(onlyRoomId: item.roomId);
    _queue = _queue.where((q) => q.actionId != actionId).toList();
    await _persistQueue();
    _infoBanner = 'Refreshed Room ${item.roomId} from server and cleared stale action.';
    notifyListeners();
  }

  Future<void> retryQueueItem(String actionId) async {
    final idx = _queue.indexWhere((q) => q.actionId == actionId);
    if (idx < 0) return;
    _replaceQueueItem(_queue[idx].copyWith(syncState: SyncState.pendingSync, clearError: true));
    await _persistQueue();
    notifyListeners();
    await syncQueue();
  }

  Future<void> clearConfirmedQueueItems() async {
    _queue = _queue.where((q) => q.syncState != SyncState.confirmed).toList();
    await _persistQueue();
    notifyListeners();
  }

  void _replaceQueueItem(QueueItem updated) {
    _queue = _queue.map((q) => q.actionId == updated.actionId ? updated : q).toList();
  }

  void _updateCachedRoom(RoomAssignment room) {
    final idx = _rooms.indexWhere((r) => r.roomId == room.roomId);
    if (idx >= 0) {
      _rooms[idx] = room;
    } else {
      _rooms.add(room);
    }
  }

  void _attachConfirmedIssue(String roomId, IssueReport issue) {
    final idx = _rooms.indexWhere((r) => r.roomId == roomId);
    if (idx < 0) return;
    final room = _rooms[idx];
    final exists = room.issues.any((i) => i.actionId == issue.actionId);
    if (exists) return;
    _rooms[idx] = room.copyWith(issues: [issue, ...room.issues]);
  }
}
