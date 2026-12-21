import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../state/app_controller.dart';
import '../theme.dart';
import '../widgets/status_badges.dart';
import 'queue_screen.dart';
import 'room_detail_screen.dart';

class RoomsScreen extends StatelessWidget {
  final AppController controller;
  const RoomsScreen({super.key, required this.controller});

  static final _timeFmt = DateFormat('HH:mm');

  Future<void> _confirmLogout(BuildContext context) async {
    final pending = controller.attentionCount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(
          pending > 0
              ? 'Signing out will clear your cached room details and $pending queued/blocked action(s) from this device.'
              : 'Signing out will clear your cached room assignments from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.logout(clearQueuedActions: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final user = c.currentUser;
    final rooms = c.filteredRooms;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Assigned Rooms'),
            if (user != null)
              Text(
                '${user.name} · ${user.role.label}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.mutedInk,
                ),
              ),
          ],
        ),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: 'Sync queue',
                icon: const Icon(Icons.sync_alt),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => QueueScreen(controller: c)),
                ),
              ),
              if (c.attentionCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: c.conflictCount > 0
                          ? const Color(0xFFDC2626)
                          : const Color(0xFFD97706),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${c.attentionCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => _confirmLogout(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => c.refreshRooms(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ConnectionBar(controller: c),
            if (c.errorBanner != null) ...[
              const SizedBox(height: 10),
              _BannerCard(
                message: c.errorBanner!,
                isError: true,
                onDismiss: c.clearBanners,
              ),
            ] else if (c.infoBanner != null) ...[
              const SizedBox(height: 10),
              _BannerCard(
                message: c.infoBanner!,
                isError: false,
                onDismiss: c.clearBanners,
              ),
            ],
            const SizedBox(height: 12),

            // Progress counters
            _ProgressCard(controller: c),
            const SizedBox(height: 14),

            // Search & filters
            TextField(
              onChanged: c.setSearchQuery,
              decoration: InputDecoration(
                hintText: 'Search room number or type…',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                suffixIcon: c.searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: c.resetFilters,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('All Status'),
                    selected: c.statusFilter == null,
                    onSelected: (_) => c.setStatusFilter(null),
                  ),
                  const SizedBox(width: 6),
                  for (final s in RoomStatus.values) ...[
                    FilterChip(
                      label: Text(s.label),
                      selected: c.statusFilter == s,
                      onSelected: (sel) => c.setStatusFilter(sel ? s : null),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('All Priority'),
                    selected: c.priorityFilter == null,
                    onSelected: (_) => c.setPriorityFilter(null),
                  ),
                  const SizedBox(width: 6),
                  for (final p in RoomPriority.values) ...[
                    FilterChip(
                      label: Text(p.label),
                      selected: c.priorityFilter == p,
                      onSelected: (sel) => c.setPriorityFilter(sel ? p : null),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Rooms list / loading / empty state
            if (c.isLoading && c.allRooms.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (rooms.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.bed_outlined, size: 36, color: AppTheme.mutedInk),
                      const SizedBox(height: 8),
                      const Text(
                        'No rooms match your filters.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: c.resetFilters,
                        child: const Text('Reset Filters'),
                      ),
                    ],
                  ),
                ),
              )
            else
              for (final room in rooms) ...[
                _RoomCard(
                  room: room,
                  pendingAction: c.pendingStatusUpdateFor(room.roomId),
                  timeLabel: _timeFmt.format(room.updatedAt.toLocal()),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RoomDetailScreen(controller: c, roomId: room.roomId),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _ConnectionBar extends StatelessWidget {
  final AppController controller;
  const _ConnectionBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: c.isOnline ? const Color(0xFFF0FDFA) : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: c.isOnline ? const Color(0xFF99F6E4) : const Color(0xFFFDE68A),
        ),
      ),
      child: Row(
        children: [
          Icon(
            c.isOnline ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
            size: 18,
            color: c.isOnline ? AppTheme.primaryDark : const Color(0xFF92400E),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.isOnline
                      ? (c.isSyncing ? 'Syncing changes…' : 'Live · Real-time sync active')
                      : 'Offline · Queuing changes locally',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.isOnline ? AppTheme.primaryDark : const Color(0xFF92400E),
                  ),
                ),
                if (c.lastSyncedAt != null)
                  Text(
                    'Last synced ${DateFormat('HH:mm:ss').format(c.lastSyncedAt!.toLocal())}',
                    style: const TextStyle(fontSize: 11, color: AppTheme.mutedInk),
                  ),
              ],
            ),
          ),
          if (c.pendingQueueCount > 0)
            TextButton.icon(
              onPressed: (c.isSyncing || !c.isOnline) ? null : c.syncQueue,
              icon: const Icon(Icons.sync, size: 16),
              label: Text('Sync (${c.pendingQueueCount})'),
            ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  final AppController controller;
  const _ProgressCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Shift Progress',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${c.readyCount + c.inspectedCount}/${c.totalRooms} done',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: c.completionFraction,
                minHeight: 7,
                backgroundColor: const Color(0xFFE2E8F0),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Counter(label: 'Pending', count: c.pendingCount, color: const Color(0xFF475569)),
                _Counter(label: 'Cleaning', count: c.cleaningCount, color: const Color(0xFFB45309)),
                _Counter(label: 'Ready', count: c.readyCount, color: AppTheme.primary),
                _Counter(label: 'Inspected', count: c.inspectedCount, color: const Color(0xFF15803D)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _Counter({required this.label, required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
          ),
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.mutedInk)),
        ],
      ),
    );
  }
}

class _RoomCard extends StatelessWidget {
  final RoomAssignment room;
  final QueueItem? pendingAction;
  final String timeLabel;
  final VoidCallback onTap;

  const _RoomCard({
    required this.room,
    required this.pendingAction,
    required this.timeLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceTint,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF99F6E4)),
                    ),
                    child: Text(
                      'Room ${room.roomId}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppTheme.primaryDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          room.type,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        Text(
                          'Floor ${room.floor} · v${room.version} · Updated $timeLabel',
                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedInk),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppTheme.mutedInk),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  PriorityBadge(priority: room.priority),
                  RoomStatusBadge(status: room.status),
                  if (pendingAction != null) SyncStateBadge(state: pendingAction!.syncState),
                  if (room.issues.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${room.issues.length} issue(s)',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
              if (pendingAction != null) ...[
                const SizedBox(height: 8),
                Text(
                  pendingAction!.syncState == SyncState.conflict
                      ? 'Conflict: server changed while update to ${pendingAction!.payload['status']} was queued. Tap to refresh & review.'
                      : 'Local update queued: → ${pendingAction!.payload['status']} (NOT confirmed yet).',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: pendingAction!.syncState == SyncState.conflict
                        ? const Color(0xFF991B1B)
                        : const Color(0xFF92400E),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  const _BannerCard({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isError ? const Color(0xFFFEE2E2) : const Color(0xFFE0F2FE);
    final fg = isError ? const Color(0xFF991B1B) : const Color(0xFF075985);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(isError ? Icons.warning_amber_rounded : Icons.info_outline, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w500)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 16, color: fg),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
