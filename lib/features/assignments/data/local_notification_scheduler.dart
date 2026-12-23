import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../domain/assignment.dart';
import 'assignment_reminder_scheduler.dart';

/// Adapter that turns assignment reminders into OS local notifications.
class LocalNotificationScheduler implements AssignmentReminderScheduler {
  LocalNotificationScheduler(this._plugin, {Clock? clock})
      : _clock = clock ?? DateTime.now;

  final FlutterLocalNotificationsPlugin _plugin;
  final Clock _clock;

  static const _channelId = 'assignments';
  static const _channelName = 'Assignment reminders';
  static const _channelDescription =
      'Reminders before assignment due dates';

  static Future<void> initializePlugin(
    FlutterLocalNotificationsPlugin plugin,
  ) async {
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
    );
  }

  @override
  Future<void> syncAll(List<Assignment> assignments) async {
    final reminders = buildScheduledReminders(assignments, _clock());
    await _plugin.cancelAll();
    for (final reminder in reminders) {
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        // TZDateTime.from keeps the absolute instant regardless of location.
        scheduledDate: tz.TZDateTime.from(reminder.when, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: reminder.payload,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  @override
  Future<void> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      await android.requestNotificationsPermission();
      return;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      await ios.requestPermissions(alert: true, badge: true, sound: true);
    }
  }
}
