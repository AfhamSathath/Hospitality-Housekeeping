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

        return Scaffold(
          appBar: AppBar(
            title: const Text('Offline Sync Queue'),
            actions: [
              if (items.any((q) => q.syncState == SyncState.confirmed))
                TextButton(
                  onPressed: controller.clearConfirmedQueueItems,
                  child: const Text('Clear Confirmed'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              controller.isOnline ? 'Connection: Online' : 'Connection: Offline',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${controller.pendingQueueCount} pending · ${controller.conflictCount} conflict · ${items.where((q) => q.syncState == SyncState.confirmed).length} confirmed',
                              style: const TextStyle(fontSize: 12, color: AppTheme.mutedInk),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: (!controller.isOnline || controller.isSyncing)
                            ? null
                            : controller.syncQueue,
                        icon: controller.isSyncing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.sync),
                        label: const Text('Sync Now'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (items.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 36, color: AppTheme.mutedInk),
                        SizedBox(height: 8),
                        Text(
                          'Offline queue is empty.',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Offline status changes and issue reports appear here in FIFO order with stable action IDs.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: AppTheme.mutedInk),
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final item in items) ...[
                  _QueueItemCard(item: item, controller: controller, formatter: _fmt),
                  const SizedBox(height: 10),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.summary,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                SyncStateBadge(state: item.syncState),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Action ID: ${item.actionId}',
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: AppTheme.mutedInk),
            ),
            Text(
              'Actor: ${item.actorStaffId} · Created: ${formatter.format(item.createdAt.toLocal())} · Attempts: ${item.attempts}',
              style: const TextStyle(fontSize: 11, color: AppTheme.mutedInk),
            ),
            if (item.issueRef != null) ...[
              const SizedBox(height: 4),
              Text(
                'Confirmed Issue Ref: ${item.issueRef}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF166534),
                ),
              ),
            ],
            if (item.serverEventId != null) ...[
              const SizedBox(height: 2),
              Text(
                'Server Event: ${item.serverEventId}',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF166534)),
              ),
            ],
            if (item.lastError != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: item.syncState == SyncState.conflict
                      ? const Color(0xFFFEE2E2)
                      : const Color(0xFFFFEDD5),
                  borderRadius: BorderRadius.circular(8),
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
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF991B1B)),
                onPressed: () => controller.acceptServerAndDiscardConflict(item.actionId),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Refresh Server & Discard Stale'),
              ),
            ] else if (item.syncState == SyncState.retrying || item.syncState == SyncState.pendingSync) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: controller.isOnline ? () => controller.retryQueueItem(item.actionId) : null,
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Retry with Same Action ID'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
