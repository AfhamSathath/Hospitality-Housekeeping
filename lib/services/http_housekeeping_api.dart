import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'housekeeping_api.dart';

class HttpHousekeepingApi implements HousekeepingApi {
  final String baseUrl;
  final http.Client _client;
  final Duration timeout;

  HttpHousekeepingApi({
    required this.baseUrl,
    http.Client? client,
    this.timeout = const Duration(seconds: 6),
  }) : _client = client ?? http.Client();

  @override
  String get modeLabel => 'Live Mock API ($baseUrl)';

  Uri _uri(String path) {
    final trimmed = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return Uri.parse('$trimmed$path');
  }

  Map<String, String> _headers({String? token, String? actionId}) {
    final map = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      map['Authorization'] = 'Bearer $token';
    }
    if (actionId != null && actionId.isNotEmpty) {
      map['X-Action-Id'] = actionId;
    }
    return map;
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() request) async {
    try {
      final response = await request().timeout(timeout);
      final body = response.body.isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(response.body) as Map<String, dynamic>);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return body;
      }

      RoomAssignment? serverRoom;
      if (body['serverRoom'] is Map<String, dynamic>) {
        serverRoom = RoomAssignment.fromJson(body['serverRoom'] as Map<String, dynamic>);
      }

      throw ApiException(
        statusCode: response.statusCode,
        code: body['error'] as String? ?? 'HTTP_${response.statusCode}',
        message: body['message'] as String? ?? 'Request failed (${response.statusCode})',
        serverRoom: serverRoom,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        code: 'TIMEOUT',
        message: 'Server request timed out. Action stays queued for safe retry.',
      );
    } on SocketException catch (e) {
      throw ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: 'Cannot reach server (${e.message}).',
      );
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        code: 'CLIENT_ERROR',
        message: 'Network error: $e',
      );
    }
  }

  @override
  Future<bool> pingHealth() async {
    try {
      final response = await _client
          .get(_uri('/health'), headers: _headers())
          .timeout(const Duration(seconds: 2, milliseconds: 500));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AuthSession> login({required String username, required String password}) async {
    final json = await _send(
      () => _client.post(
        _uri('/auth/login'),
        headers: _headers(),
        body: jsonEncode({'username': username, 'password': password}),
      ),
    );
    return AuthSession.fromJson(json);
  }

  @override
  Future<void> logout({required String token}) async {
    try {
      await _send(
        () => _client.post(
          _uri('/auth/logout'),
          headers: _headers(token: token),
        ),
      );
    } catch (_) {
      // Local logout must always succeed even when offline.
    }
  }

  @override
  Future<List<RoomAssignment>> getMyRooms({required String token}) async {
    final json = await _send(
      () => _client.get(_uri('/me/rooms'), headers: _headers(token: token)),
    );
    final rooms = (json['rooms'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(RoomAssignment.fromJson)
        .toList();
    return rooms;
  }

  @override
  Future<RoomAssignment> getRoom({required String token, required String roomId}) async {
    final json = await _send(
      () => _client.get(_uri('/rooms/$roomId'), headers: _headers(token: token)),
    );
    return RoomAssignment.fromJson(json['room'] as Map<String, dynamic>);
  }

  @override
  Future<StatusUpdateResult> updateRoomStatus({
    required String token,
    required String roomId,
    required RoomStatus targetStatus,
    required int expectedVersion,
    required String actionId,
  }) async {
    final json = await _send(
      () => _client.patch(
        _uri('/rooms/$roomId/status'),
        headers: _headers(token: token, actionId: actionId),
        body: jsonEncode({
          'status': targetStatus.apiValue,
          'version': expectedVersion,
          'actionId': actionId,
        }),
      ),
    );
    return StatusUpdateResult(
      actionId: json['actionId'] as String? ?? actionId,
      eventId: json['eventId'] as String? ?? 'EVT-OK',
      confirmedAt: DateTime.tryParse(json['confirmedAt'] as String? ?? '') ?? DateTime.now().toUtc(),
      room: RoomAssignment.fromJson(json['room'] as Map<String, dynamic>),
      idempotentReplay: json['idempotentReplay'] as bool? ?? false,
    );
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
    final json = await _send(
      () => _client.post(
        _uri('/issues'),
        headers: _headers(token: token, actionId: actionId),
        body: jsonEncode({
          'actionId': actionId,
          'roomId': roomId,
          'category': category,
          'notes': notes,
          'createdAt': createdAt.toIso8601String(),
          'attachment': attachment?.toJson(),
        }),
      ),
    );
    final issueJson = json['issue'] as Map<String, dynamic>;
    return IssueCreateResult(
      actionId: json['actionId'] as String? ?? actionId,
      eventId: json['eventId'] as String? ?? 'EVT-OK',
      issueRef: json['issueRef'] as String? ?? (issueJson['issueRef'] as String? ?? 'ISS-UNKNOWN'),
      confirmedAt: DateTime.tryParse(json['confirmedAt'] as String? ?? '') ?? DateTime.now().toUtc(),
      issue: IssueReport.fromJson(issueJson),
      idempotentReplay: json['idempotentReplay'] as bool? ?? false,
    );
  }

  @override
  Future<void> resetFixtures() async {
    await _send(() => _client.post(_uri('/__fixture/reset'), headers: _headers()));
  }

  @override
  Future<void> simulateServerVersionBump({required String roomId, RoomStatus? status}) async {
    await _send(
      () => _client.post(
        _uri('/__fixture/bump-version'),
        headers: _headers(),
        body: jsonEncode({
          'roomId': roomId,
          if (status != null) 'status': status.apiValue,
        }),
      ),
    );
  }

  @override
  Future<void> injectFault({int? networkFailRemaining, bool? force401Next, bool? force409Next}) async {
    await _send(
      () => _client.post(
        _uri('/__fixture/fault'),
        headers: _headers(),
        body: jsonEncode({
          'networkFailRemaining': ?networkFailRemaining,
          'force401Next': ?force401Next,
          'force409Next': ?force409Next,
        }),
      ),
    );
  }
}
