import 'dart:convert';

enum UserRole {
  housekeeper,
  inspector;

  String get label => switch (this) {
        UserRole.housekeeper => 'Housekeeper',
        UserRole.inspector => 'Inspector',
      };

  static UserRole fromString(String value) =>
      value.toLowerCase() == 'inspector' ? UserRole.inspector : UserRole.housekeeper;
}

enum RoomPriority {
  urgent,
  high,
  normal,
  low;

  String get label => switch (this) {
        RoomPriority.urgent => 'Urgent',
        RoomPriority.high => 'High',
        RoomPriority.normal => 'Normal',
        RoomPriority.low => 'Low',
      };

  int get sortOrder => switch (this) {
        RoomPriority.urgent => 0,
        RoomPriority.high => 1,
        RoomPriority.normal => 2,
        RoomPriority.low => 3,
      };

  static RoomPriority fromString(String value) {
    switch (value.toLowerCase()) {
      case 'urgent':
        return RoomPriority.urgent;
      case 'high':
        return RoomPriority.high;
      case 'low':
        return RoomPriority.low;
      default:
        return RoomPriority.normal;
    }
  }
}

enum RoomStatus {
  pending,
  cleaning,
  ready,
  inspected;

  String get label => switch (this) {
        RoomStatus.pending => 'Pending',
        RoomStatus.cleaning => 'Cleaning',
        RoomStatus.ready => 'Ready',
        RoomStatus.inspected => 'Inspected',
      };

  String get apiValue => label;

  static RoomStatus fromString(String value) {
    switch (value.toLowerCase()) {
      case 'cleaning':
        return RoomStatus.cleaning;
      case 'ready':
        return RoomStatus.ready;
      case 'inspected':
        return RoomStatus.inspected;
      default:
        return RoomStatus.pending;
    }
  }
}

enum SyncState {
  /// Saved locally in form/draft before submission.
  saved,

  /// Queued locally; NOT confirmed by server yet.
  pendingSync,

  /// Currently being transmitted to the server.
  syncing,

  /// Transient failure (network / 503); will retry with the same actionId.
  retrying,

  /// Stopped due to HTTP 409 version conflict. User must refresh/review.
  conflict,

  /// Non-retryable error (e.g., 401 unauthorized, 403 forbidden, 400 validation).
  failed,

  /// Confirmed by server with event/issueRef.
  confirmed;

  String get label => switch (this) {
        SyncState.saved => 'Saved',
        SyncState.pendingSync => 'Pending Sync',
        SyncState.syncing => 'Syncing…',
        SyncState.retrying => 'Retry Pending',
        SyncState.conflict => 'Conflict',
        SyncState.failed => 'Failed',
        SyncState.confirmed => 'Confirmed',
      };

  static SyncState fromString(String value) {
    return SyncState.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SyncState.pendingSync,
    );
  }
}

enum QueueActionType {
  statusUpdate,
  createIssue;

  String get label => switch (this) {
        QueueActionType.statusUpdate => 'Status Update',
        QueueActionType.createIssue => 'Issue Report',
      };

  static QueueActionType fromString(String value) =>
      value == 'createIssue' ? QueueActionType.createIssue : QueueActionType.statusUpdate;
}

class StaffUser {
  final String staffId;
  final String username;
  final String name;
  final UserRole role;
  final String shift;

  const StaffUser({
    required this.staffId,
    required this.username,
    required this.name,
    required this.role,
    required this.shift,
  });

  factory StaffUser.fromJson(Map<String, dynamic> json) {
    return StaffUser(
      staffId: json['staffId'] as String? ?? '',
      username: json['username'] as String? ?? '',
      name: json['name'] as String? ?? '',
      role: UserRole.fromString(json['role'] as String? ?? 'housekeeper'),
      shift: json['shift'] as String? ?? 'Morning',
    );
  }

  Map<String, dynamic> toJson() => {
        'staffId': staffId,
        'username': username,
        'name': name,
        'role': role.name,
        'shift': shift,
      };
}

class IssueAttachment {
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final bool synthetic;

  const IssueAttachment({
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    this.synthetic = true,
  });

  String get readableSize {
    if (sizeBytes >= 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(sizeBytes / 1024).round()} KB';
  }

  factory IssueAttachment.fromJson(Map<String, dynamic> json) {
    return IssueAttachment(
      fileName: json['fileName'] as String? ?? 'synthetic_photo.jpg',
      mimeType: json['mimeType'] as String? ?? 'image/jpeg',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      synthetic: json['synthetic'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'fileName': fileName,
        'mimeType': mimeType,
        'sizeBytes': sizeBytes,
        'synthetic': synthetic,
      };
}

class IssueReport {
  final String? issueRef;
  final String actionId;
  final String roomId;
  final String staffId;
  final String category;
  final String notes;
  final IssueAttachment? attachment;
  final SyncState syncState;
  final DateTime createdAt;
  final DateTime? confirmedAt;

  const IssueReport({
    this.issueRef,
    required this.actionId,
    required this.roomId,
    required this.staffId,
    required this.category,
    required this.notes,
    this.attachment,
    required this.syncState,
    required this.createdAt,
    this.confirmedAt,
  });

  factory IssueReport.fromJson(Map<String, dynamic> json) {
    final statusStr = (json['syncState'] as String?) ?? (json['status'] as String?) ?? 'confirmed';
    final state = statusStr.toLowerCase() == 'confirmed'
        ? SyncState.confirmed
        : SyncState.fromString(statusStr);
    return IssueReport(
      issueRef: json['issueRef'] as String?,
      actionId: json['actionId'] as String? ?? '',
      roomId: json['roomId'] as String? ?? '',
      staffId: json['staffId'] as String? ?? '',
      category: json['category'] as String? ?? 'Other',
      notes: json['notes'] as String? ?? '',
      attachment: json['attachment'] is Map<String, dynamic>
          ? IssueAttachment.fromJson(json['attachment'] as Map<String, dynamic>)
          : null,
      syncState: state,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now().toUtc(),
      confirmedAt: json['confirmedAt'] != null
          ? DateTime.tryParse(json['confirmedAt'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'issueRef': issueRef,
        'actionId': actionId,
        'roomId': roomId,
        'staffId': staffId,
        'category': category,
        'notes': notes,
        'attachment': attachment?.toJson(),
        'syncState': syncState.name,
        'createdAt': createdAt.toIso8601String(),
        'confirmedAt': confirmedAt?.toIso8601String(),
      };
}

class RoomAssignment {
  final String roomId;
  final int floor;
  final String type;
  final RoomPriority priority;
  final RoomStatus status;
  final int version;
  final String assignedStaffId;
  final DateTime checkoutAt;
  final DateTime updatedAt;
  final String updatedBy;
  final String notes;
  final List<RoomStatus> allowedNextStatuses;
  final List<IssueReport> issues;

  const RoomAssignment({
    required this.roomId,
    required this.floor,
    required this.type,
    required this.priority,
    required this.status,
    required this.version,
    required this.assignedStaffId,
    required this.checkoutAt,
    required this.updatedAt,
    required this.updatedBy,
    required this.notes,
    required this.allowedNextStatuses,
    this.issues = const [],
  });

  RoomAssignment copyWith({
    RoomStatus? status,
    int? version,
    DateTime? updatedAt,
    String? updatedBy,
    String? notes,
    List<RoomStatus>? allowedNextStatuses,
    List<IssueReport>? issues,
  }) {
    return RoomAssignment(
      roomId: roomId,
      floor: floor,
      type: type,
      priority: priority,
      status: status ?? this.status,
      version: version ?? this.version,
      assignedStaffId: assignedStaffId,
      checkoutAt: checkoutAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
      notes: notes ?? this.notes,
      allowedNextStatuses: allowedNextStatuses ?? this.allowedNextStatuses,
      issues: issues ?? this.issues,
    );
  }

  factory RoomAssignment.fromJson(Map<String, dynamic> json) {
    final allowedRaw = (json['allowedNextStatuses'] as List<dynamic>? ?? [])
        .map((e) => RoomStatus.fromString(e.toString()))
        .toList();
    final issuesRaw = (json['issues'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(IssueReport.fromJson)
        .toList();
    return RoomAssignment(
      roomId: json['roomId'] as String? ?? '',
      floor: (json['floor'] as num?)?.toInt() ?? 1,
      type: json['type'] as String? ?? 'Standard Room',
      priority: RoomPriority.fromString(json['priority'] as String? ?? 'Normal'),
      status: RoomStatus.fromString(json['status'] as String? ?? 'Pending'),
      version: (json['version'] as num?)?.toInt() ?? 1,
      assignedStaffId: json['assignedStaffId'] as String? ?? '',
      checkoutAt: DateTime.tryParse(json['checkoutAt'] as String? ?? '') ?? DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now().toUtc(),
      updatedBy: json['updatedBy'] as String? ?? 'system',
      notes: json['notes'] as String? ?? '',
      allowedNextStatuses: allowedRaw,
      issues: issuesRaw,
    );
  }

  Map<String, dynamic> toJson() => {
        'roomId': roomId,
        'floor': floor,
        'type': type,
        'priority': priority.label,
        'status': status.apiValue,
        'version': version,
        'assignedStaffId': assignedStaffId,
        'checkoutAt': checkoutAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'updatedBy': updatedBy,
        'notes': notes,
        'allowedNextStatuses': allowedNextStatuses.map((e) => e.apiValue).toList(),
        'issues': issues.map((e) => e.toJson()).toList(),
      };
}

/// Persistent offline queue record.
/// Contains stable [actionId], [expectedVersion], [actorStaffId], and [createdAt].
class QueueItem {
  final String actionId;
  final QueueActionType type;
  final String roomId;
  final String actorStaffId;
  final int expectedVersion;
  final DateTime createdAt;
  final Map<String, dynamic> payload;
  final SyncState syncState;
  final int attempts;
  final String? lastError;
  final String? serverEventId;
  final String? issueRef;
  final RoomAssignment? conflictServerRoom;
  final DateTime? confirmedAt;

  const QueueItem({
    required this.actionId,
    required this.type,
    required this.roomId,
    required this.actorStaffId,
    required this.expectedVersion,
    required this.createdAt,
    required this.payload,
    required this.syncState,
    this.attempts = 0,
    this.lastError,
    this.serverEventId,
    this.issueRef,
    this.conflictServerRoom,
    this.confirmedAt,
  });

  bool get isPending =>
      syncState == SyncState.pendingSync ||
      syncState == SyncState.retrying ||
      syncState == SyncState.syncing;

  bool get isBlocked => syncState == SyncState.conflict || syncState == SyncState.failed;

  String get summary {
    if (type == QueueActionType.statusUpdate) {
      final target = payload['status'] ?? 'Unknown';
      return 'Room $roomId → $target (expected v$expectedVersion)';
    }
    final cat = payload['category'] ?? 'Issue';
    return 'Room $roomId · $cat issue';
  }

  QueueItem copyWith({
    SyncState? syncState,
    int? attempts,
    String? lastError,
    bool clearError = false,
    String? serverEventId,
    String? issueRef,
    RoomAssignment? conflictServerRoom,
    bool clearConflict = false,
    DateTime? confirmedAt,
    int? expectedVersion,
  }) {
    return QueueItem(
      actionId: actionId,
      type: type,
      roomId: roomId,
      actorStaffId: actorStaffId,
      expectedVersion: expectedVersion ?? this.expectedVersion,
      createdAt: createdAt,
      payload: payload,
      syncState: syncState ?? this.syncState,
      attempts: attempts ?? this.attempts,
      lastError: clearError ? null : (lastError ?? this.lastError),
      serverEventId: serverEventId ?? this.serverEventId,
      issueRef: issueRef ?? this.issueRef,
      conflictServerRoom: clearConflict ? null : (conflictServerRoom ?? this.conflictServerRoom),
      confirmedAt: confirmedAt ?? this.confirmedAt,
    );
  }

  factory QueueItem.fromJson(Map<String, dynamic> json) {
    return QueueItem(
      actionId: json['actionId'] as String? ?? '',
      type: QueueActionType.fromString(json['type'] as String? ?? 'statusUpdate'),
      roomId: json['roomId'] as String? ?? '',
      actorStaffId: json['actorStaffId'] as String? ?? '',
      expectedVersion: (json['expectedVersion'] as num?)?.toInt() ?? 1,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now().toUtc(),
      payload: json['payload'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['payload'] as Map<String, dynamic>)
          : <String, dynamic>{},
      syncState: SyncState.fromString(json['syncState'] as String? ?? 'pendingSync'),
      attempts: (json['attempts'] as num?)?.toInt() ?? 0,
      lastError: json['lastError'] as String?,
      serverEventId: json['serverEventId'] as String?,
      issueRef: json['issueRef'] as String?,
      conflictServerRoom: json['conflictServerRoom'] is Map<String, dynamic>
          ? RoomAssignment.fromJson(json['conflictServerRoom'] as Map<String, dynamic>)
          : null,
      confirmedAt: json['confirmedAt'] != null
          ? DateTime.tryParse(json['confirmedAt'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'actionId': actionId,
        'type': type.name,
        'roomId': roomId,
        'actorStaffId': actorStaffId,
        'expectedVersion': expectedVersion,
        'createdAt': createdAt.toIso8601String(),
        'payload': payload,
        'syncState': syncState.name,
        'attempts': attempts,
        'lastError': lastError,
        'serverEventId': serverEventId,
        'issueRef': issueRef,
        'conflictServerRoom': conflictServerRoom?.toJson(),
        'confirmedAt': confirmedAt?.toIso8601String(),
      };

  static String encodeList(List<QueueItem> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<QueueItem> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded.whereType<Map<String, dynamic>>().map(QueueItem.fromJson).toList();
  }
}

class AuthSession {
  final String token;
  final StaffUser user;

  const AuthSession({required this.token, required this.user});

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        token: json['token'] as String? ?? '',
        user: StaffUser.fromJson(json['user'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'token': token,
        'user': user.toJson(),
      };
}

class StatusUpdateResult {
  final String actionId;
  final String eventId;
  final DateTime confirmedAt;
  final RoomAssignment room;
  final bool idempotentReplay;

  const StatusUpdateResult({
    required this.actionId,
    required this.eventId,
    required this.confirmedAt,
    required this.room,
    this.idempotentReplay = false,
  });
}

class IssueCreateResult {
  final String actionId;
  final String eventId;
  final String issueRef;
  final DateTime confirmedAt;
  final IssueReport issue;
  final bool idempotentReplay;

  const IssueCreateResult({
    required this.actionId,
    required this.eventId,
    required this.issueRef,
    required this.confirmedAt,
    required this.issue,
    this.idempotentReplay = false,
  });
}

const List<String> kIssueCategories = [
  'Plumbing',
  'Electrical',
  'Linens',
  'Appliance',
  'Cleanliness',
  'Safety',
  'Other',
];
