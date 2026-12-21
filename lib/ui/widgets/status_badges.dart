import 'package:flutter/material.dart';

import '../../models/models.dart';

class PriorityBadge extends StatelessWidget {
  final RoomPriority priority;
  const PriorityBadge({super.key, required this.priority});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (priority) {
      RoomPriority.urgent => (const Color(0xFFFEE2E2), const Color(0xFF991B1B), Icons.priority_high),
      RoomPriority.high => (const Color(0xFFFFEDD5), const Color(0xFF9A3412), Icons.keyboard_arrow_up),
      RoomPriority.normal => (const Color(0xFFE0F2FE), const Color(0xFF075985), Icons.remove),
      RoomPriority.low => (const Color(0xFFF1F5F9), const Color(0xFF475569), Icons.keyboard_arrow_down),
    };

    return Semantics(
      label: 'Priority ${priority.label}',
      child: _Pill(label: priority.label, bg: bg, fg: fg, icon: icon),
    );
  }
}

class RoomStatusBadge extends StatelessWidget {
  final RoomStatus status;
  const RoomStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (status) {
      RoomStatus.pending => (const Color(0xFFF1F5F9), const Color(0xFF334155), Icons.schedule),
      RoomStatus.cleaning => (const Color(0xFFFEF3C7), const Color(0xFF92400E), Icons.cleaning_services_outlined),
      RoomStatus.ready => (const Color(0xFFCCFBF1), const Color(0xFF115E59), Icons.check_circle_outline),
      RoomStatus.inspected => (const Color(0xFFDCFCE7), const Color(0xFF166534), Icons.verified_outlined),
    };

    return Semantics(
      label: 'Server status ${status.label}',
      child: _Pill(label: status.label, bg: bg, fg: fg, icon: icon),
    );
  }
}

class SyncStateBadge extends StatelessWidget {
  final SyncState state;
  const SyncStateBadge({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (state) {
      SyncState.saved => (const Color(0xFFE2E8F0), const Color(0xFF334155), Icons.save_outlined),
      SyncState.pendingSync => (const Color(0xFFFEF3C7), const Color(0xFF92400E), Icons.cloud_upload_outlined),
      SyncState.syncing => (const Color(0xFFDBEAFE), const Color(0xFF1E40AF), Icons.sync),
      SyncState.retrying => (const Color(0xFFFFEDD5), const Color(0xFF9A3412), Icons.refresh),
      SyncState.conflict => (const Color(0xFFFEE2E2), const Color(0xFF991B1B), Icons.warning_amber_rounded),
      SyncState.failed => (const Color(0xFFFECACA), const Color(0xFF7F1D1D), Icons.error_outline),
      SyncState.confirmed => (const Color(0xFFDCFCE7), const Color(0xFF166534), Icons.verified),
    };

    return Semantics(
      label: 'Sync state ${state.label}',
      child: _Pill(label: state.label, bg: bg, fg: fg, icon: icon),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final IconData icon;

  const _Pill({
    required this.label,
    required this.bg,
    required this.fg,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}
