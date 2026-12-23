import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/assignments/presentation/assignment_controller.dart';
import 'package:lemontrackai/features/home/presentation/widgets/assignments_due_card.dart';
import 'package:lemontrackai/providers/notifications_provider.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Thursday 2026-12-24 10:00 local.
  final fixedNow = DateTime(2026, 12, 24, 10);

  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    container = ProviderContainer(
      overrides: [
        assignmentClockProvider.overrideWithValue(() => fixedNow),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> seed(String id, String title, DateTime due) {
    return container.read(assignmentLinkServiceProvider).createAssignment(
          Assignment(
            id: id,
            title: title,
            subject: 'Math',
            dueDate: due,
          ),
        );
  }

  Future<void> pumpCard(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: AssignmentsDueCard())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('hides itself when nothing is pending', (tester) async {
    await pumpCard(tester);
    expect(find.text('Assignments'), findsNothing);
  });

  testWidgets('shows overdue and due-today assignments', (tester) async {
    await seed('overdue', 'Late essay', DateTime(2026, 12, 23, 9));
    await seed('today', 'Today quiz', DateTime(2026, 12, 24, 20));
    await pumpCard(tester);

    expect(find.text('Assignments'), findsOneWidget);
    expect(find.text('Late essay'), findsOneWidget);
    expect(find.text('Today quiz'), findsOneWidget);
    expect(find.text('View all'), findsOneWidget);
  });

  testWidgets('caps the list at three items', (tester) async {
    await seed('a1', 'One', DateTime(2026, 12, 24, 20));
    await seed('a2', 'Two', DateTime(2026, 12, 24, 21));
    await seed('a3', 'Three', DateTime(2026, 12, 24, 22));
    await seed('a4', 'Four', DateTime(2026, 12, 24, 23));
    await pumpCard(tester);

    expect(find.text('One'), findsOneWidget);
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('Four'), findsNothing);
  });

  testWidgets('shows the reminder row when reminders are enabled', (
    tester,
  ) async {
    await seed('overdue', 'Late essay', DateTime(2026, 12, 23, 9));
    await pumpCard(tester);
    expect(find.byKey(const Key('assignments-reminder-row')), findsOneWidget);
  });

  testWidgets('suppresses the reminder row when reminders are turned off', (
    tester,
  ) async {
    await seed('overdue', 'Late essay', DateTime(2026, 12, 23, 9));
    container.read(notificationsProvider.notifier).setReminders(false);
    await pumpCard(tester);
    expect(find.byKey(const Key('assignments-reminder-row')), findsNothing);
    expect(find.text('Late essay'), findsOneWidget);
  });

  testWidgets('long titles truncate without overflow', (tester) async {
    await seed(
      'long',
      'A very long assignment title that keeps going and going ' * 6,
      DateTime(2026, 12, 24, 20),
    );
    await pumpCard(tester);
    expect(tester.takeException(), isNull);
  });
}
