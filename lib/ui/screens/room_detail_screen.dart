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
        final pendingStatus = roomQueue
            .cast<QueueItem?>()
            .firstWhere(
              (q) => q!.type == QueueActionType.statusUpdate && q.isPending,
              orElse: () => null,
            );
        final isInspector = controller.currentUser?.role == UserRole.inspector;

        return Scaffold(
          appBar: AppBar(
            title: Text('Room ${room.roomId}'),
            actions: [
              IconButton(
                tooltip: 'Refresh from server',
                icon: const Icon(Icons.refresh),
                onPressed: () => controller.refreshRooms(onlyRoomId: room.roomId),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Summary card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            room.type,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Server v${room.version}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.mutedInk,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          PriorityBadge(priority: room.priority),
                          RoomStatusBadge(status: room.status),
                          if (pendingStatus != null) SyncStateBadge(state: pendingStatus.syncState),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        room.notes.isEmpty ? 'No special notes for this room.' : room.notes,
                        style: const TextStyle(fontSize: 14, color: AppTheme.ink),
                      ),
                      const Divider(height: 24),
                      _MetaRow(label: 'Floor', value: 'Floor ${room.floor}'),
                      _MetaRow(label: 'Checkout', value: _dtFmt.format(room.checkoutAt.toLocal())),
                      _MetaRow(label: 'Last Updated', value: _dtFmt.format(room.updatedAt.toLocal())),
                      _MetaRow(label: 'Updated By', value: room.updatedBy),
                    ],
                  ),
                ),
              ),

              // Conflict review banner (409)
              if (conflictItem != null) ...[
                const SizedBox(height: 14),
                Card(
                  color: const Color(0xFFFEF2F2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, color: Color(0xFF991B1B)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Version Conflict Detected (409)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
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
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Your queued action: → ${conflictItem.payload['status']} (expected v${conflictItem.expectedVersion})',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Latest server state: ${conflictItem.conflictServerRoom!.status.label} (v${conflictItem.conflictServerRoom!.version})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF991B1B),
                          ),
                          onPressed: () =>
                              controller.acceptServerAndDiscardConflict(conflictItem.actionId),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Refresh Server & Discard Stale Action'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // Allowed workflow actions
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Allowed Actions',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      if (pendingStatus != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Pending local update to "${pendingStatus.payload['status']}" (Action ${pendingStatus.actionId.substring(0, 8)}…). Not confirmed by server yet.',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                          ),
                        ),
                      ],
                      if (room.allowedNextStatuses.isEmpty)
                        Text(
                          room.status == RoomStatus.ready && !isInspector
                              ? 'Room is marked Ready. Only an authorized Inspector can transition Ready → Inspected.'
                              : room.status == RoomStatus.inspected
                                  ? 'Inspection completed. No further status transitions available.'
                                  : 'No status actions available for your role on this room.',
                          style: const TextStyle(fontSize: 13, color: AppTheme.mutedInk),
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
                                      ? Icons.check_circle_outline
                                      : Icons.verified_outlined,
                            ),
                            label: Text(
                              next == RoomStatus.cleaning
                                  ? 'Start Cleaning'
                                  : next == RoomStatus.ready
                                      ? 'Mark Ready'
                                      : 'Mark Inspected (Inspector)',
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
                        icon: const Icon(Icons.report_problem_outlined),
                        label: const Text('Report Issue'),
                      ),
                    ],
                  ),
                ),
              ),

              // Room issues (confirmed + pending)
              const SizedBox(height: 14),
              Text(
                'Issues (${room.issues.length + roomQueue.where((q) => q.type == QueueActionType.createIssue && q.syncState != SyncState.confirmed).length})',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              // Pending local issues
              for (final q in roomQueue.where(
                  (q) => q.type == QueueActionType.createIssue && q.syncState != SyncState.confirmed))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      title: Text(q.payload['category'] as String? ?? 'Issue'),
                      subtitle: Text(
                        '${q.payload['notes'] ?? ''}\nPending confirmation · no reference assigned yet',
                        style: const TextStyle(fontSize: 12),
                      ),
                      isThreeLine: true,
                      trailing: SyncStateBadge(state: q.syncState),
                    ),
                  ),
                ),
              // Confirmed server issues
              for (final issue in room.issues)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  issue.category,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              SyncStateBadge(state: issue.syncState),
                            ],
                          ),
                          if (issue.issueRef != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Ref: ${issue.issueRef}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryDark,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(issue.notes, style: const TextStyle(fontSize: 13)),
                          if (issue.attachment != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(Icons.image_outlined, size: 14, color: AppTheme.mutedInk),
                                const SizedBox(width: 4),
                                Text(
                                  '${issue.attachment!.fileName} (${issue.attachment!.readableSize})',
                                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedInk),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              if (room.issues.isEmpty &&
                  roomQueue
                      .where((q) =>
                          q.type == QueueActionType.createIssue &&
                          q.syncState != SyncState.confirmed)
                      .isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No issues reported for this room yet.',
                      style: TextStyle(fontSize: 13, color: AppTheme.mutedInk),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;
  const _MetaRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: AppTheme.mutedInk)),
          Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
