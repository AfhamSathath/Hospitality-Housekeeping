import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../state/app_controller.dart';
import '../theme.dart';
import '../widgets/status_badges.dart';

class QueueScreen extends StatelessWidget {
  final AppController controller;
  const QueueScreen({super.key, required this.controller});

  static final _fmt = DateFormat('MMM d, HH:mm:ss');

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = List<QueueItem>.from(controller.queueItems)
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final confirmedCount = items.where((q) => q.syncState == SyncState.confirmed).length;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Sync Queue'),
            actions: [
              if (confirmedCount > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextButton(
                    onPressed: controller.clearConfirmedQueueItems,
                    child: const Text('Clear Done'),
                  ),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              // Summary card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: AppTheme.heroGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: AppTheme.softShadow,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            controller.isOnline ? 'CONNECTION ONLINE' : 'CONNECTION OFFLINE',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${controller.pendingQueueCount} pending · ${controller.conflictCount} conflict · $confirmedCount done',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.primaryDark,
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: (!controller.isOnline || controller.isSyncing)
                          ? null
                          : controller.syncQueue,
                      icon: controller.isSyncing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.primaryDark,
                              ),
                            )
                          : const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Sync'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: const BoxDecoration(
                          color: AppTheme.surfaceTint,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.cloud_done_rounded,
                            size: 30, color: AppTheme.primary),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'All caught up',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Pending offline updates and issue reports will appear here in FIFO order.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: AppTheme.mutedInk),
                      ),
                    ],
                  ),
                )
              else
                for (final item in items) ...[
                  _QueueItemCard(item: item, controller: controller, formatter: _fmt),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _QueueItemCard extends StatelessWidget {
  final QueueItem item;
  final AppController controller;
  final DateFormat formatter;

  const _QueueItemCard({
    required this.item,
    required this.controller,
    required this.formatter,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.cardBorder),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  item.type == QueueActionType.statusUpdate
                      ? Icons.cleaning_services_outlined
                      : Icons.report_problem_outlined,
                  size: 18,
                  color: AppTheme.primaryDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.summary,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ),
              SyncStateBadge(state: item.syncState),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF6F8FA),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'ID: ${item.actionId}',
              style: const TextStyle(
                fontSize: 10.5,
                fontFamily: 'monospace',
                color: AppTheme.mutedInk,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Actor: ${item.actorStaffId} · ${formatter.format(item.createdAt.toLocal())} · Attempts: ${item.attempts}',
            style: const TextStyle(fontSize: 11.5, color: AppTheme.mutedInk),
          ),
          if (item.issueRef != null) ...[
            const SizedBox(height: 6),
            Text(
              'Confirmed Ref: ${item.issueRef}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Color(0xFF15803D),
              ),
            ),
          ],
          if (item.serverEventId != null) ...[
            const SizedBox(height: 2),
            Text(
              'Server Event: ${item.serverEventId}',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF15803D)),
            ),
          ],
          if (item.lastError != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: item.syncState == SyncState.conflict
                    ? const Color(0xFFFEF2F2)
                    : const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: item.syncState == SyncState.conflict
                      ? const Color(0xFFFECACA)
                      : const Color(0xFFFED7AA),
                ),
              ),
              child: Text(
                item.lastError!,
                style: TextStyle(
                  fontSize: 12,
                  color: item.syncState == SyncState.conflict
                      ? const Color(0xFF991B1B)
                      : const Color(0xFF9A3412),
                ),
              ),
            ),
          ],
          if (item.syncState == SyncState.conflict) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
              onPressed: () => controller.acceptServerAndDiscardConflict(item.actionId),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh Server & Discard Stale'),
            ),
          ] else if (item.syncState == SyncState.retrying || item.syncState == SyncState.pendingSync) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: controller.isOnline ? () => controller.retryQueueItem(item.actionId) : null,
              icon: const Icon(Icons.replay_rounded, size: 18),
              label: const Text('Retry with Same Action ID'),
            ),
          ],
        ],
      ),
    );
  }
}
