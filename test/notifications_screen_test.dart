import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/data/assignment_reminder_scheduler.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/settings/presentation/notifications_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingScheduler implements AssignmentReminderScheduler {
  int syncAllCalls = 0;
  int cancelAllCalls = 0;
  int permissionRequests = 0;

  void reset() {
    syncAllCalls = 0;
    cancelAllCalls = 0;
    permissionRequests = 0;
  }

  @override
  Future<void> syncAll(List<Assignment> assignments) async {
    syncAllCalls++;
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }

  @override
  Future<void> requestPermission() async {
    permissionRequests++;
  }
}

void main() {
  late _RecordingScheduler scheduler;
  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    scheduler = _RecordingScheduler();
    container = ProviderContainer(
      overrides: [
        assignmentReminderSchedulerProvider.overrideWithValue(scheduler),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('turning reminders off cancels scheduled notifications', (
    tester,
  ) async {
    await pump(tester);
    scheduler.reset();

    await tester.tap(find.widgetWithText(SwitchListTile, 'Reminders'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(scheduler.cancelAllCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('turning reminders on requests permission and reschedules', (
    tester,
  ) async {
    await pump(tester);
    // Turn off first so the on-toggle is a real transition.
    await tester.tap(find.widgetWithText(SwitchListTile, 'Reminders'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    scheduler.reset();

    await tester.tap(find.widgetWithText(SwitchListTile, 'Reminders'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(scheduler.permissionRequests, 1);
    expect(scheduler.syncAllCalls, greaterThanOrEqualTo(1));
  });
}
