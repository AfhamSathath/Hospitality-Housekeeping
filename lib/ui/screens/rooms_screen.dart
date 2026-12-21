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

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'HK';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final pending = controller.attentionCount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?', style: TextStyle(fontWeight: FontWeight.w800)),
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
        toolbarHeight: 68,
        title: Row(
          children: [
            if (user != null) ...[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: AppTheme.heroGradient,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials(user.name),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Assigned Rooms',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                  ),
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
            ),
          ],
        ),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: 'Sync queue',
                style: IconButton.styleFrom(backgroundColor: const Color(0xFFF1F5F9)),
                icon: const Icon(Icons.sync_alt_rounded, size: 20, color: AppTheme.ink),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => QueueScreen(controller: c)),
                ),
              ),
              if (c.attentionCount > 0)
                Positioned(
                  right: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: c.conflictCount > 0
                          ? const Color(0xFFDC2626)
                          : const Color(0xFFD97706),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Text(
                      '${c.attentionCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Sign out',
              style: IconButton.styleFrom(backgroundColor: const Color(0xFFF1F5F9)),
              icon: const Icon(Icons.logout_rounded, size: 20, color: AppTheme.ink),
              onPressed: () => _confirmLogout(context),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () => c.refreshRooms(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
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
            const SizedBox(height: 14),

            // Progress summary hero card
            _ProgressCard(controller: c),
            const SizedBox(height: 16),

            // Search bar
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: AppTheme.softShadow,
              ),
              child: TextField(
                onChanged: c.setSearchQuery,
                decoration: InputDecoration(
                  fillColor: Colors.white,
                  hintText: 'Search room number or type…',
                  prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.subtleInk),
                  isDense: true,
                  suffixIcon: c.searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: c.resetFilters,
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Status filter pills
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('All Status'),
                    selected: c.statusFilter == null,
                    onSelected: (_) => c.setStatusFilter(null),
                  ),
                  const SizedBox(width: 8),
                  for (final s in RoomStatus.values) ...[
                    FilterChip(
                      label: Text(s.label),
                      selected: c.statusFilter == s,
                      onSelected: (sel) => c.setStatusFilter(sel ? s : null),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('All Priority'),
                    selected: c.priorityFilter == null,
                    onSelected: (_) => c.setPriorityFilter(null),
                  ),
                  const SizedBox(width: 8),
                  for (final p in RoomPriority.values) ...[
                    FilterChip(
                      label: Text(p.label),
                      selected: c.priorityFilter == p,
                      onSelected: (sel) => c.setPriorityFilter(sel ? p : null),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Section header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Rooms (${rooms.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                    letterSpacing: -0.2,
                  ),
                ),
                if (c.statusFilter != null ||
                    c.priorityFilter != null ||
                    c.searchQuery.isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: c.resetFilters,
                    child: const Text('Clear filters'),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Rooms list / loading / empty state
            if (c.isLoading && c.allRooms.isEmpty)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
              )
            else if (rooms.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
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
                      child: const Icon(Icons.bed_outlined, size: 30, color: AppTheme.primary),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No rooms match your filters',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Try clearing your search or status filter.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.mutedInk),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: c.resetFilters,
                      child: const Text('Reset Filters'),
                    ),
                  ],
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
                const SizedBox(height: 12),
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
    final online = c.isOnline;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: online ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: online ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: online ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
              boxShadow: [
                BoxShadow(
                  color: (online ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                      .withValues(alpha: 0.45),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  online
                      ? (c.isSyncing ? 'Syncing changes…' : 'Live · Real-time sync active')
                      : 'Offline · Queuing changes locally',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: online ? AppTheme.primaryDark : const Color(0xFF92400E),
                  ),
                ),
                if (c.lastSyncedAt != null)
                  Text(
                    'Last updated ${DateFormat('HH:mm:ss').format(c.lastSyncedAt!.toLocal())}',
                    style: const TextStyle(fontSize: 11, color: AppTheme.mutedInk),
                  ),
              ],
            ),
          ),
          if (c.pendingQueueCount > 0)
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              onPressed: (c.isSyncing || !c.isOnline) ? null : c.syncQueue,
              icon: const Icon(Icons.sync_rounded, size: 15),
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
    final done = c.readyCount + c.inspectedCount;
    final pct = (c.completionFraction * 100).round();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppTheme.heroGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SHIFT PROGRESS',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$done of ${c.totalRooms} rooms complete',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                ),
                child: Text(
                  '$pct%',
                  style: const TextStyle(
                    color: Color(0xFFF6D9A3),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: c.completionFraction,
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF6D9A3)),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _MiniStat(label: 'Pending', count: c.pendingCount),
              const SizedBox(width: 8),
              _MiniStat(label: 'Cleaning', count: c.cleaningCount),
              const SizedBox(width: 8),
              _MiniStat(label: 'Ready', count: c.readyCount),
              const SizedBox(width: 8),
              _MiniStat(label: 'Inspected', count: c.inspectedCount),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final int count;
  const _MiniStat({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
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
    final accent = PriorityBadge.accentColor(room.priority);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.cardBorder),
        boxShadow: AppTheme.softShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 5, color: accent),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceTint,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Text(
                                  'Room ${room.roomId}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: AppTheme.primaryDark,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      room.type,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                        color: AppTheme.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Floor ${room.floor} · v${room.version} · $timeLabel',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppTheme.mutedInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF3F6F8),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppTheme.mutedInk,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 7,
                            runSpacing: 6,
                            children: [
                              PriorityBadge(priority: room.priority),
                              RoomStatusBadge(status: room.status),
                              if (pendingAction != null) SyncStateBadge(state: pendingAction!.syncState),
                              if (room.issues.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: AppTheme.cardBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.report_gmailerrorred_rounded,
                                          size: 13, color: AppTheme.mutedInk),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${room.issues.length} issue${room.issues.length == 1 ? '' : 's'}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.mutedInk,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          if (pendingAction != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: pendingAction!.syncState == SyncState.conflict
                                    ? const Color(0xFFFEF2F2)
                                    : const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    pendingAction!.syncState == SyncState.conflict
                                        ? Icons.warning_rounded
                                        : Icons.schedule_rounded,
                                    size: 14,
                                    color: pendingAction!.syncState == SyncState.conflict
                                        ? const Color(0xFFB91C1C)
                                        : const Color(0xFFB45309),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      pendingAction!.syncState == SyncState.conflict
                                          ? 'Version conflict — tap to review & refresh.'
                                          : 'Queued: → ${pendingAction!.payload['status']} (awaiting confirmation)',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: pendingAction!.syncState == SyncState.conflict
                                            ? const Color(0xFF991B1B)
                                            : const Color(0xFF92400E),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
    final bg = isError ? const Color(0xFFFEF2F2) : const Color(0xFFF0F9FF);
    final border = isError ? const Color(0xFFFECACA) : const Color(0xFFBAE6FD);
    final fg = isError ? const Color(0xFF991B1B) : const Color(0xFF0369A1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(isError ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
              size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 16, color: fg),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
