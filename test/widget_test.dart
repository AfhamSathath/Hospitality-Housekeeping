import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:housekeeping_companion/main.dart';
import 'package:housekeeping_companion/models/models.dart';
import 'package:housekeeping_companion/services/embedded_mock_api.dart';
import 'package:housekeeping_companion/services/local_store.dart';
import 'package:housekeeping_companion/services/photo_permission_service.dart';
import 'package:housekeeping_companion/state/app_controller.dart';

Future<(AppController, EmbeddedMockApi, LocalStore)> _bootstrap({
  EmbeddedMockApi? existingApi,
  bool resetPrefs = true,
}) async {
  if (resetPrefs) {
    SharedPreferences.setMockInitialValues({});
  }
  final prefs = await SharedPreferences.getInstance();
  final store = LocalStore(prefs);
  final api = existingApi ?? EmbeddedMockApi(latency: Duration.zero);
  final controller = AppController(
    store: store,
    api: api,
    enableRealtimePolling: false,
  );
  await controller.initialize();
  return (controller, api, store);
}

void main() {
  group('APP-03 Mandatory Acceptance Criteria', () {
    test('AC-01: Offline status update and issue persist across restart and sync once each', () async {
      final (controller1, api, _) = await _bootstrap();
      final loggedIn = await controller1.login(username: 'maria.santos', password: 'password123');
      expect(loggedIn, isTrue);

      // Go offline and queue status update + text-only issue
      await controller1.setOnline(false);
      final room101 = controller1.findRoom('101')!;
      final statusAction = await controller1.queueStatusUpdate(
        room: room101,
        targetStatus: RoomStatus.cleaning,
      );
      final issueAction = await controller1.queueIssueReport(
        room: room101,
        category: 'Linens',
        notes: 'Extra hand towel missing near vanity.',
      );

      expect(statusAction.syncState, SyncState.pendingSync);
      expect(issueAction.syncState, SyncState.pendingSync);
      expect(api.confirmedStatusEventCount, 0);
      expect(api.confirmedIssueEventCount, 0);

      // Simulate full app restart (new AppController, same SharedPreferences + server)
      final (controller2, _, _) = await _bootstrap(existingApi: api, resetPrefs: false);
      expect(controller2.isAuthenticated, isTrue);
      expect(controller2.queueItems.length, 2);
      expect(controller2.pendingQueueCount, 2);

      // Reconnect & verify auto-sync emits exactly one event each
      await controller2.setOnline(true);
      await controller2.syncQueue();

      expect(api.confirmedStatusEventCount, 1);
      expect(api.confirmedIssueEventCount, 1);
      expect(controller2.findRoom('101')!.status, RoomStatus.cleaning);

      final syncedIssue = controller2.queueItems.firstWhere((q) => q.actionId == issueAction.actionId);
      expect(syncedIssue.syncState, SyncState.confirmed);
      expect(syncedIssue.issueRef, matches(RegExp(r'^ISS-2026-\d{4}$')));

      // Explicit retry with same actionId must NOT duplicate server event
      await controller2.retryQueueItem(statusAction.actionId);
      expect(api.confirmedStatusEventCount, 1);
    });

    test('AC-02: Stale version conflict (409) stops action without blind overwrite', () async {
      final (controller, api, _) = await _bootstrap();
      await controller.login(username: 'maria.santos', password: 'password123');

      final room101 = controller.findRoom('101')!;
      expect(room101.version, 1);

      // Server advances version behind client's back
      await api.simulateServerVersionBump(roomId: '101', status: RoomStatus.cleaning);

      final result = await controller.queueStatusUpdate(
        room: room101,
        targetStatus: RoomStatus.cleaning,
      );

      expect(result.syncState, SyncState.conflict);
      expect(result.conflictServerRoom, isNotNull);
      expect(result.conflictServerRoom!.version, 2);
      expect(result.conflictServerRoom!.status, RoomStatus.cleaning);
      expect(controller.conflictCount, 1);

      // Safe recovery: refresh server and discard stale action
      await controller.acceptServerAndDiscardConflict(result.actionId);
      expect(controller.conflictCount, 0);
      expect(controller.findRoom('101')!.version, 2);
      expect(controller.findRoom('101')!.status, RoomStatus.cleaning);
    });

    test('AC-03: Denied photo permission allows text-only issue and validates attachments', () async {
      final (controller, _, _) = await _bootstrap();
      await controller.login(username: 'maria.santos', password: 'password123');

      controller.photoService.simulateDenied = true;
      final perm = await controller.photoService.requestPermissionIfNeeded();
      expect(perm, PhotoPermissionState.denied);

      // Text-only report succeeds cleanly
      final room101 = controller.findRoom('101')!;
      final created = await controller.queueIssueReport(
        room: room101,
        category: 'Electrical',
        notes: 'Bedside lamp switch flickers intermittently.',
        attachment: null,
      );
      expect(created.syncState, SyncState.confirmed);
      expect(created.issueRef, isNotNull);

      // Attachment validation rejects invalid MIME type and oversized file
      const badMime = IssueAttachment(
        fileName: 'doc.pdf',
        mimeType: 'application/pdf',
        sizeBytes: 1000,
      );
      const tooBig = IssueAttachment(
        fileName: 'huge.png',
        mimeType: 'image/png',
        sizeBytes: 6 * 1024 * 1024,
      );
      const valid = IssueAttachment(
        fileName: 'ok.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 300 * 1024,
      );
      expect(PhotoPermissionService.validateAttachment(badMime).isValid, isFalse);
      expect(PhotoPermissionService.validateAttachment(tooBig).isValid, isFalse);
      expect(PhotoPermissionService.validateAttachment(valid).isValid, isTrue);
    });

    test('AC-04: Staff sees only assigned rooms; logout clears cache and isolates accounts', () async {
      final (controller, _, store) = await _bootstrap();
      await controller.login(username: 'maria.santos', password: 'password123');

      final mariaIds = controller.allRooms.map((r) => r.roomId).toList()..sort();
      expect(mariaIds, ['101', '204', '305']);

      // Queue an offline update under Maria
      await controller.setOnline(false);
      await controller.queueStatusUpdate(
        room: controller.findRoom('101')!,
        targetStatus: RoomStatus.cleaning,
      );
      expect(controller.queueItems.length, 1);

      // Logout must wipe Maria's cached rooms & queue
      await controller.logout(clearQueuedActions: true);
      expect(controller.isAuthenticated, isFalse);
      expect(controller.allRooms, isEmpty);
      expect(controller.queueItems, isEmpty);
      expect(store.loadRooms('staff-maria'), isEmpty);
      expect(store.loadQueue('staff-maria'), isEmpty);

      // Login as David Chen -> sees only David's rooms, zero items from Maria
      await controller.setOnline(true);
      await controller.login(username: 'david.chen', password: 'password123');
      final davidIds = controller.allRooms.map((r) => r.roomId).toList()..sort();
      expect(davidIds, ['412', '508']);
      expect(controller.queueItems, isEmpty);
    });

    test('Transient 503 failure marks item retrying then succeeds once with same actionId', () async {
      final (controller, api, _) = await _bootstrap();
      await controller.login(username: 'maria.santos', password: 'password123');
      await api.injectFault(networkFailRemaining: 1);

      final item = await controller.queueStatusUpdate(
        room: controller.findRoom('101')!,
        targetStatus: RoomStatus.cleaning,
      );
      expect(item.syncState, SyncState.retrying);
      expect(api.confirmedStatusEventCount, 0);

      // Retry same actionId -> succeeds cleanly
      await controller.retryQueueItem(item.actionId);
      final updated = controller.queueItems.firstWhere((q) => q.actionId == item.actionId);
      expect(updated.syncState, SyncState.confirmed);
      expect(api.confirmedStatusEventCount, 1);
    });

    test('Inspector role can mark Ready room Inspected', () async {
      final (controller, _, _) = await _bootstrap();
      await controller.login(username: 'elena.ross', password: 'password123');
      final room305 = controller.findRoom('305')!;
      expect(room305.status, RoomStatus.ready);
      expect(room305.allowedNextStatuses, contains(RoomStatus.inspected));

      final res = await controller.queueStatusUpdate(
        room: room305,
        targetStatus: RoomStatus.inspected,
      );
      expect(res.syncState, SyncState.confirmed);
      expect(controller.findRoom('305')!.status, RoomStatus.inspected);
    });
  });

  group('Widget smoke test', () {
    testWidgets('Login flow displays Maria assigned rooms and progress counters', (tester) async {
      final (controller, _, _) = await _bootstrap();
      await tester.pumpWidget(HousekeepingApp(controller: controller));

      expect(find.text('Housekeeping Companion'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'maria.santos');
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Assigned Rooms'), findsOneWidget);
      final vList = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Room 204'), 200, scrollable: vList);
      expect(find.text('Room 204'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Room 101'), 200, scrollable: vList);
      expect(find.text('Room 101'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Room 305'), 200, scrollable: vList);
      expect(find.text('Room 305'), findsOneWidget);
      // David's rooms must NOT be visible
      expect(find.text('Room 412'), findsNothing);
      expect(find.text('Room 508'), findsNothing);
      // Demo fixture button removed
      expect(find.byIcon(Icons.science_outlined), findsNothing);
    });
  });
}
