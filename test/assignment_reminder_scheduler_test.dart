import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/data/assignment_reminder_scheduler.dart';
import 'package:lemontrackai/features/assignments/data/local_notification_scheduler.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:timezone/timezone.dart' as tz;

/// Stands in for the Android platform implementation so the real
/// [FlutterLocalNotificationsPlugin] dispatches into recorded calls instead of
/// a method channel.
class _FakeAndroidPlugin extends AndroidFlutterLocalNotificationsPlugin {
  final scheduled = <Map<String, Object?>>[];
  int cancelAllCalls = 0;
  int initializeCalls = 0;
  int permissionRequests = 0;

  @override
  Future<bool> initialize({
    required AndroidInitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    initializeCalls++;
    return true;
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required tz.TZDateTime scheduledDate,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
    AndroidNotificationDetails? notificationDetails,
    AndroidScheduleMode scheduleMode = AndroidScheduleMode.exact,
  }) async {
    scheduled.add({
      'id': id,
      'when': scheduledDate,
      'title': title,
      'body': body,
      'payload': payload,
      'mode': scheduleMode,
    });
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }

  @override
  Future<bool?> requestNotificationsPermission() async {
    permissionRequests++;
    return true;
  }
}

Assignment _a({
  String id = 'a1',
  String title = 'Lab report',
  String subject = 'Physics',
  required DateTime dueDate,
  AssignmentStatus status = AssignmentStatus.pending,
  Duration reminderOffset = const Duration(hours: 1),
}) {
  return Assignment(
    id: id,
    title: title,
    subject: subject,
    dueDate: dueDate,
    status: status,
    reminderOffset: reminderOffset,
  );
}

void main() {
  final now = DateTime(2026, 12, 24, 10);
  late _FakeAndroidPlugin fake;

  setUp(() {
    fake = _FakeAndroidPlugin();
    FlutterLocalNotificationsPlatform.instance = fake;
  });

  tearDown(() {
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
  });

  group('notificationIdFor', () {
    test('is stable and non-negative 31-bit', () {
      final a = notificationIdFor('a1');
      expect(a, notificationIdFor('a1'));
      expect(a, greaterThanOrEqualTo(0));
      expect(a, lessThanOrEqualTo(0x7fffffff));
    });

    test('differs for different ids', () {
      expect(notificationIdFor('a1'), isNot(notificationIdFor('a2')));
    });
  });

  group('buildScheduledReminders', () {
    test('schedules at due date minus offset and skips done and past', () {
      final reminders = buildScheduledReminders([
        _a(id: 'future', dueDate: DateTime(2026, 12, 26, 23)),
        _a(
          id: 'done',
          dueDate: DateTime(2026, 12, 26, 23),
          status: AssignmentStatus.done,
        ),
        _a(id: 'past', dueDate: DateTime(2026, 12, 24, 9)),
      ], now);

      expect(reminders, hasLength(1));
      expect(reminders.single.id, notificationIdFor('future'));
      expect(reminders.single.when, DateTime(2026, 12, 26, 22));
      expect(reminders.single.payload, 'future');
      expect(reminders.single.body, contains('Lab report'));
      expect(reminders.single.body, contains('Physics'));
    });

    test('assignments with the same due time get distinct ids', () {
      final due = DateTime(2026, 12, 26, 23);
      final reminders = buildScheduledReminders([
        _a(id: 'one', dueDate: due),
        _a(id: 'two', dueDate: due),
      ], now);
      expect(reminders.map((r) => r.id).toSet(), hasLength(2));
    });

    test('"At due" reminder schedules at the due time when it is in the future', () {
      final reminders = buildScheduledReminders([
        _a(
          id: 'atdue',
          dueDate: DateTime(2026, 12, 24, 12),
          reminderOffset: Duration.zero,
        ),
      ], now);
      expect(reminders.single.when, DateTime(2026, 12, 24, 12));
    });
  });

  group('LocalNotificationScheduler', () {
    test('initializePlugin initializes the plugin', () async {
      await LocalNotificationScheduler.initializePlugin(
        FlutterLocalNotificationsPlugin(),
      );
      expect(fake.initializeCalls, 1);
    });

    test('syncAll cancels first then schedules future reminders', () async {
      final scheduler = LocalNotificationScheduler(
        FlutterLocalNotificationsPlugin(),
        clock: () => now,
      );

      await scheduler.syncAll([
        _a(id: 'future', dueDate: DateTime(2026, 12, 26, 23)),
        _a(
          id: 'done',
          dueDate: DateTime(2026, 12, 26, 23),
          status: AssignmentStatus.done,
        ),
        _a(id: 'past', dueDate: DateTime(2026, 12, 24, 9)),
      ]);

      expect(fake.cancelAllCalls, 1);
      expect(fake.scheduled, hasLength(1));
      final entry = fake.scheduled.single;
      expect(entry['id'], notificationIdFor('future'));
      expect(entry['title'], 'Assignment reminder');
      expect(entry['payload'], 'future');
      expect(
        (entry['when'] as tz.TZDateTime).millisecondsSinceEpoch,
        DateTime(2026, 12, 26, 22).millisecondsSinceEpoch,
      );
      expect(entry['mode'], AndroidScheduleMode.inexactAllowWhileIdle);
    });

    test('same due time schedules two distinct notifications', () async {
      final scheduler = LocalNotificationScheduler(
        FlutterLocalNotificationsPlugin(),
        clock: () => now,
      );
      final due = DateTime(2026, 12, 26, 23);

      await scheduler.syncAll([
        _a(id: 'one', dueDate: due),
        _a(id: 'two', dueDate: due),
      ]);

      expect(fake.scheduled, hasLength(2));
      expect(fake.scheduled.map((e) => e['id']).toSet(), hasLength(2));
    });

    test('cancelAll forwards to the plugin', () async {
      final scheduler = LocalNotificationScheduler(
        FlutterLocalNotificationsPlugin(),
        clock: () => now,
      );
      await scheduler.cancelAll();
      expect(fake.cancelAllCalls, 1);
    });

    test('requestPermission asks the platform implementation', () async {
      final scheduler = LocalNotificationScheduler(
        FlutterLocalNotificationsPlugin(),
        clock: () => now,
      );
      await scheduler.requestPermission();
      expect(fake.permissionRequests, 1);
    });
  });
}
