import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app.dart';
import 'features/assignments/data/assignment_reminder_scheduler.dart';
import 'features/assignments/data/local_notification_scheduler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.roboto();
  final notifications = FlutterLocalNotificationsPlugin();
  try {
    await LocalNotificationScheduler.initializePlugin(notifications);
  } catch (_) {
    // Platform channel unavailable (e.g. desktop/tests): reminders fall back
    // to in-app only.
  }
  runApp(
    ProviderScope(
      overrides: [
        assignmentReminderSchedulerProvider.overrideWithValue(
          LocalNotificationScheduler(notifications),
        ),
      ],
      child: const LemonApp(),
    ),
  );
}