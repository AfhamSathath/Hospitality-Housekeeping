import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// Persists session, per-user cached rooms, and per-user offline action queue.
///
/// Privacy & isolation guarantee:
///  - All rooms and queue entries are strictly namespaced by `staffId`.
///  - On logout, the previous user's active session AND cached private room
///    data are cleared immediately (and queued items are never exposed to any
///    other staff account).
class LocalStore {
  static const _sessionKey = 'hk_active_session';
  static const _apiModeKey = 'hk_api_mode_live';
  static const _apiUrlKey = 'hk_api_base_url';
  static const _lastSyncPrefix = 'hk_last_sync_';
  static const _roomsPrefix = 'hk_rooms_';
  static const _queuePrefix = 'hk_queue_';

  final SharedPreferences _prefs;

  LocalStore(this._prefs);

  static Future<LocalStore> create() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalStore(prefs);
  }

  // API configuration
  bool get useLiveApi => _prefs.getBool(_apiModeKey) ?? true;
  Future<void> setUseLiveApi(bool value) => _prefs.setBool(_apiModeKey, value);

  String get apiBaseUrl => _prefs.getString(_apiUrlKey) ?? 'http://10.0.2.2:3000';
  Future<void> setApiBaseUrl(String value) => _prefs.setString(_apiUrlKey, value.trim());

  // Session
  AuthSession? loadSession() {
    final raw = _prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession(AuthSession session) =>
      _prefs.setString(_sessionKey, jsonEncode(session.toJson()));

  Future<void> clearSession() => _prefs.remove(_sessionKey);

  // Per-user room cache
  List<RoomAssignment> loadRooms(String staffId) {
    final raw = _prefs.getString('$_roomsPrefix$staffId');
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().map(RoomAssignment.fromJson).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveRooms(String staffId, List<RoomAssignment> rooms) => _prefs.setString(
        '$_roomsPrefix$staffId',
        jsonEncode(rooms.map((e) => e.toJson()).toList()),
      );

  DateTime? loadLastSync(String staffId) {
    final raw = _prefs.getString('$_lastSyncPrefix$staffId');
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> saveLastSync(String staffId, DateTime time) =>
      _prefs.setString('$_lastSyncPrefix$staffId', time.toIso8601String());

  // Per-user offline queue
  List<QueueItem> loadQueue(String staffId) {
    final raw = _prefs.getString('$_queuePrefix$staffId');
    if (raw == null || raw.isEmpty) return const [];
    try {
      return QueueItem.decodeList(raw);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveQueue(String staffId, List<QueueItem> items) =>
      _prefs.setString('$_queuePrefix$staffId', QueueItem.encodeList(items));

  /// Clears active session AND private cached rooms/timestamps for [staffId].
  /// If [clearQueue] is true, removes queued actions for [staffId] as well.
  Future<void> clearUserData(String staffId, {bool clearQueue = true}) async {
    await _prefs.remove(_sessionKey);
    await _prefs.remove('$_roomsPrefix$staffId');
    await _prefs.remove('$_lastSyncPrefix$staffId');
    if (clearQueue) {
      await _prefs.remove('$_queuePrefix$staffId');
    }
  }
}
