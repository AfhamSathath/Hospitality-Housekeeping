import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../state/app_controller.dart';
import '../theme.dart';
import '../widgets/status_badges.dart';
import 'issue_report_screen.dart';

class RoomDetailScreen extends StatelessWidget {
  final AppController controller;
  final String roomId;

  const RoomDetailScreen({
    super.key,
    required this.controller,
    required this.roomId,
  });

  static final _dtFmt = DateFormat('MMM d, HH:mm');

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final room = controller.findRoom(roomId);
        if (room == null) {
          return Scaffold(
            appBar: AppBar(title: Text('Room $roomId')),
            body: const Center(child: Text('Room is no longer available in this session.')),
          );
        }

        final roomQueue = controller.queueForRoom(roomId);
        final conflictItem = roomQueue
            .cast<QueueItem?>()
            .firstWhere((q) => q!.syncState == SyncState.conflict, orElse: () => null);
        final pendingStatus = roomQueue.cast<QueueItem?>().firstWhere(
              (q) => q!.type == QueueActionType.statusUpdate && q.isPending,
              orElse: () => null,
            );
        final isInspector = controller.currentUser?.role == UserRole.inspector;
        final pendingIssues = roomQueue
            .where((q) => q.type == QueueActionType.createIssue && q.syncState != SyncState.confirmed)
            .toList();

        return Scaffold(
          appBar: AppBar(
            title: Text('Room ${room.roomId}'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: IconButton(
                  tooltip: 'Refresh from server',
                  style: IconButton.styleFrom(backgroundColor: const Color(0xFFF1F5F9)),
                  icon: const Icon(Icons.refresh_rounded, size: 20, color: AppTheme.ink),
                  onPressed: () => controller.refreshRooms(onlyRoomId: room.roomId),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              // Elevated room summary hero
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.cardBorder),
                  boxShadow: AppTheme.softShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            gradient: AppTheme.heroGradient,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'ROOM',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1,
                                ),
                              ),
                              Text(
                                room.roomId,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                room.type,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.ink,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 7,
                                runSpacing: 6,
                                children: [
                                  PriorityBadge(priority: room.priority),
                                  RoomStatusBadge(status: room.status),
                                  if (pendingStatus != null)
                                    SyncStateBadge(state: pendingStatus.syncState),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _WorkflowStepper(current: room.status),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF6F8FA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        room.notes.isEmpty ? 'No special notes for this room.' : room.notes,
                        style: const TextStyle(fontSize: 13.5, color: AppTheme.ink, height: 1.35),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _InfoTile(label: 'Floor', value: 'Floor ${room.floor}'),
                        const SizedBox(width: 8),
                        _InfoTile(label: 'Version', value: 'v${room.version}'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _InfoTile(
                          label: 'Checkout',
                          value: _dtFmt.format(room.checkoutAt.toLocal()),
                        ),
                        const SizedBox(width: 8),
                        _InfoTile(
                          label: 'Updated',
                          value: _dtFmt.format(room.updatedAt.toLocal()),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Conflict review banner (409)
              if (conflictItem != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.warning_rounded, color: Color(0xFFB91C1C)),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Version Conflict Detected (409)',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: Color(0xFF991B1B),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        conflictItem.lastError ??
                            'Another update changed this room on the server. Blind overwrite is blocked.',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF7F1D1D)),
                      ),
                      if (conflictItem.conflictServerRoom != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Queued action: → ${conflictItem.payload['status']} (expected v${conflictItem.expectedVersion})',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Latest server state: ${conflictItem.conflictServerRoom!.status.label} (v${conflictItem.conflictServerRoom!.version})',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
                        onPressed: () =>
                            controller.acceptServerAndDiscardConflict(conflictItem.actionId),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Refresh Server & Discard Stale Action'),
                      ),
                    ],
                  ),
                ),
              ],

              // Action card
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.cardBorder),
                  boxShadow: AppTheme.softShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Room Actions',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.ink),
                    ),
                    const SizedBox(height: 10),
                    if (pendingStatus != null) ...[
                      Container(
                        padding: const EdgeInsets.all(11),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Text(
                          'Pending local update to "${pendingStatus.payload['status']}" (${pendingStatus.actionId.substring(0, 8)}…). Not yet confirmed by server.',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                        ),
                      ),
                    ],
                    if (room.allowedNextStatuses.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          room.status == RoomStatus.ready && !isInspector
                              ? 'Room is Ready. Only an authorized Inspector can transition Ready → Inspected.'
                              : room.status == RoomStatus.inspected
                                  ? 'Inspection complete. No further status updates available.'
                                  : 'No status actions available for your role on this room.',
                          style: const TextStyle(fontSize: 13, color: AppTheme.mutedInk),
                        ),
                      )
                    else
                      for (final next in room.allowedNextStatuses)
                        FilledButton.icon(
                          onPressed: (pendingStatus != null || conflictItem != null)
                              ? null
                              : () => controller.queueStatusUpdate(
                                    room: room,
                                    targetStatus: next,
                                  ),
                          icon: Icon(
                            next == RoomStatus.cleaning
                                ? Icons.play_arrow_rounded
                                : next == RoomStatus.ready
                                    ? Icons.check_circle_rounded
                                    : Icons.verified_rounded,
                          ),
                          label: Text(
                            next == RoomStatus.cleaning
                                ? 'Start Cleaning'
                                : next == RoomStatus.ready
                                    ? 'Mark Ready'
                                    : 'Mark Inspected',
                          ),
                        ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => IssueReportScreen(controller: controller, room: room),
                        ),
                      ),
                      icon: const Icon(Icons.report_problem_outlined, size: 19),
                      label: const Text('Report an Issue'),
                    ),
                  ],
                ),
              ),

              // Issues section
              const SizedBox(height: 18),
              Text(
                'Issues (${room.issues.length + pendingIssues.length})',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 10),
              for (final q in pendingIssues)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                q.payload['category'] as String? ?? 'Issue',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                              ),
                            ),
                            SyncStateBadge(state: q.syncState),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(q.payload['notes'] as String? ?? '', style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 4),
                        const Text(
                          'Pending confirmation · reference assigned after sync',
                          style: TextStyle(fontSize: 11, color: Color(0xFF92400E)),
                        ),
                      ],
                    ),
                  ),
                ),
              for (final issue in room.issues)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.cardBorder),
                      boxShadow: AppTheme.softShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                issue.category,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                  color: AppTheme.ink,
                                ),
                              ),
                            ),
                            SyncStateBadge(state: issue.syncState),
                          ],
                        ),
                        if (issue.issueRef != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceTint,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              issue.issueRef!,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryDark,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(issue.notes, style: const TextStyle(fontSize: 13.5, height: 1.35)),
                        if (issue.attachment != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.image_outlined, size: 15, color: AppTheme.mutedInk),
                              const SizedBox(width: 5),
                              Text(
                                '${issue.attachment!.fileName} (${issue.attachment!.readableSize})',
                                style: const TextStyle(fontSize: 11.5, color: AppTheme.mutedInk),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (room.issues.isEmpty && pendingIssues.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.check_circle_outline_rounded, color: AppTheme.primary, size: 22),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'No issues reported for this room.',
                          style: TextStyle(fontSize: 13.5, color: AppTheme.mutedInk),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _WorkflowStepper extends StatelessWidget {
  final RoomStatus current;
  const _WorkflowStepper({required this.current});

  @override
  Widget build(BuildContext context) {
    const steps = RoomStatus.values;
    final activeIdx = steps.indexOf(current);

    return Row(
      children: [
        for (int i = 0; i < steps.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    if (i > 0)
                      Expanded(
                        child: Container(
                          height: 3,
                          color: i <= activeIdx ? AppTheme.primary : const Color(0xFFE2E8F0),
                        ),
                      ),
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < activeIdx
                            ? AppTheme.primary
                            : (i == activeIdx ? AppTheme.primary : const Color(0xFFE2E8F0)),
                        border: i == activeIdx
                            ? Border.all(color: AppTheme.surfaceTint, width: 3)
                            : null,
                      ),
                      child: Icon(
                        i < activeIdx
                            ? Icons.check_rounded
                            : (i == activeIdx ? Icons.circle : Icons.circle_outlined),
                        size: i < activeIdx ? 14 : 8,
                        color: i <= activeIdx ? Colors.white : const Color(0xFF94A3B8),
                      ),
                    ),
                    if (i < steps.length - 1)
                      Expanded(
                        child: Container(
                          height: 3,
                          color: i < activeIdx ? AppTheme.primary : const Color(0xFFE2E8F0),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  steps[i].label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: i == activeIdx ? FontWeight.w800 : FontWeight.w600,
                    color: i <= activeIdx ? AppTheme.primaryDark : AppTheme.subtleInk,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  final String label;
  final String value;
  const _InfoTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFEDF1F5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.subtleInk,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
