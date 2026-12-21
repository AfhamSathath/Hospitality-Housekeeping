import '../models/models.dart';

class ApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;
  final RoomAssignment? serverRoom;

  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.serverRoom,
  });

  bool get isTransient => statusCode == 0 || statusCode == 503 || statusCode == 502 || statusCode == 504;
  bool get isConflict => statusCode == 409;
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode $code): $message';
}

/// Abstract API contract matching APP-03 backend specification.
abstract class HousekeepingApi {
  String get modeLabel;

  Future<bool> pingHealth();
  Future<AuthSession> login({required String username, required String password});
  Future<void> logout({required String token});
  Future<List<RoomAssignment>> getMyRooms({required String token});
  Future<RoomAssignment> getRoom({required String token, required String roomId});

  Future<StatusUpdateResult> updateRoomStatus({
    required String token,
    required String roomId,
    required RoomStatus targetStatus,
    required int expectedVersion,
    required String actionId,
  });

  Future<IssueCreateResult> createIssue({
    required String token,
    required String roomId,
    required String category,
    required String notes,
    required String actionId,
    required DateTime createdAt,
    IssueAttachment? attachment,
  });

  // Reproducible fixture helpers for demo/testing
  Future<void> resetFixtures();
  Future<void> simulateServerVersionBump({required String roomId, RoomStatus? status});
  Future<void> injectFault({int? networkFailRemaining, bool? force401Next, bool? force409Next});
}
