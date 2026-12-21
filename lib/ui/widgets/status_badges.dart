import 'package:flutter/material.dart';

import '../../models/models.dart';

class PriorityBadge extends StatelessWidget {
  final RoomPriority priority;
  const PriorityBadge({super.key, required this.priority});

  static Color accentColor(RoomPriority priority) => switch (priority) {
        RoomPriority.urgent => const Color(0xFFDC2626),
        RoomPriority.high => const Color(0xFFEA580C),
        RoomPriority.normal => const Color(0xFF0284C7),
        RoomPriority.low => const Color(0xFF64748B),
      };

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border, icon) = switch (priority) {
      RoomPriority.urgent => (
          const Color(0xFFFEF2F2),
          const Color(0xFFB91C1C),
          const Color(0xFFFECACA),
          Icons.local_fire_department_rounded,
        ),
      RoomPriority.high => (
          const Color(0xFFFFF7ED),
          const Color(0xFFC2410C),
          const Color(0xFFFED7AA),
          Icons.keyboard_double_arrow_up_rounded,
        ),
      RoomPriority.normal => (
          const Color(0xFFF0F9FF),
          const Color(0xFF0369A1),
          const Color(0xFFBAE6FD),
          Icons.remove_rounded,
        ),
      RoomPriority.low => (
          const Color(0xFFF8FAFC),
          const Color(0xFF475569),
          const Color(0xFFE2E8F0),
          Icons.keyboard_arrow_down_rounded,
        ),
    };

    return Semantics(
      label: 'Priority ${priority.label}',
      child: _Pill(label: priority.label, bg: bg, fg: fg, border: border, icon: icon),
    );
  }
}

class RoomStatusBadge extends StatelessWidget {
  final RoomStatus status;
  const RoomStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border, icon) = switch (status) {
      RoomStatus.pending => (
          const Color(0xFFF1F5F9),
          const Color(0xFF334155),
          const Color(0xFFCBD5E1),
          Icons.schedule_rounded,
        ),
      RoomStatus.cleaning => (
          const Color(0xFFFFFBEB),
          const Color(0xFFB45309),
          const Color(0xFFFDE68A),
          Icons.auto_awesome_rounded,
        ),
      RoomStatus.ready => (
          const Color(0xFFECFDF5),
          const Color(0xFF0B5D56),
          const Color(0xFFA7F3D0),
          Icons.check_circle_rounded,
        ),
      RoomStatus.inspected => (
          const Color(0xFFF0FDF4),
          const Color(0xFF15803D),
          const Color(0xFFBBF7D0),
          Icons.verified_rounded,
        ),
    };

    return Semantics(
      label: 'Server status ${status.label}',
      child: _Pill(label: status.label, bg: bg, fg: fg, border: border, icon: icon),
    );
  }
}

class SyncStateBadge extends StatelessWidget {
  final SyncState state;
  const SyncStateBadge({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border, icon) = switch (state) {
      SyncState.saved => (
          const Color(0xFFF1F5F9),
          const Color(0xFF334155),
          const Color(0xFFCBD5E1),
          Icons.edit_note_rounded,
        ),
      SyncState.pendingSync => (
          const Color(0xFFFFFBEB),
          const Color(0xFFB45309),
          const Color(0xFFFDE68A),
          Icons.cloud_upload_rounded,
        ),
      SyncState.syncing => (
          const Color(0xFFEFF6FF),
          const Color(0xFF1D4ED8),
          const Color(0xFFBFDBFE),
          Icons.sync_rounded,
        ),
      SyncState.retrying => (
          const Color(0xFFFFF7ED),
          const Color(0xFFC2410C),
          const Color(0xFFFED7AA),
          Icons.replay_rounded,
        ),
      SyncState.conflict => (
          const Color(0xFFFEF2F2),
          const Color(0xFFB91C1C),
          const Color(0xFFFECACA),
          Icons.warning_rounded,
        ),
      SyncState.failed => (
          const Color(0xFFFEF2F2),
          const Color(0xFF991B1B),
          const Color(0xFFFCA5A5),
          Icons.error_rounded,
        ),
      SyncState.confirmed => (
          const Color(0xFFF0FDF4),
          const Color(0xFF15803D),
          const Color(0xFFBBF7D0),
          Icons.verified_rounded,
        ),
    };

    return Semantics(
      label: 'Sync state ${state.label}',
      child: _Pill(label: state.label, bg: bg, fg: fg, border: border, icon: icon),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final Color border;
  final IconData icon;

  const _Pill({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.05,
            ),
          ),
        ],
      ),
    );
  }
}
