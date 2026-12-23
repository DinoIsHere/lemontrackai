import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/assignments/presentation/assignment_controller.dart';
import 'package:lemontrackai/features/assignments/presentation/assignments_screen.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Thursday 2026-12-24 10:00 local; Monday of that week is Dec 21.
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

  Future<Assignment> seed(
    String id,
    String title,
    DateTime due, {
    AssignmentStatus status = AssignmentStatus.pending,
  }) {
    return container.read(assignmentLinkServiceProvider).createAssignment(
          Assignment(
            id: id,
            title: title,
            subject: 'Math',
            dueDate: due,
            status: status,
          ),
        );
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AssignmentsScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('empty state renders with an add button', (tester) async {
    await pumpScreen(tester);
    expect(find.text('No assignments yet'), findsOneWidget);
    expect(find.byKey(const Key('assignment-add-fab')), findsOneWidget);
  });

  testWidgets('creating an assignment via the editor writes projections too', (
    tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('assignment-add-fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(
      find.byKey(const Key('assignment-title-field')),
      'Essay draft',
    );
    await tester.enterText(
      find.byKey(const Key('assignment-subject-field')),
      'English',
    );
    await tester.tap(find.byKey(const Key('assignment-save-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Essay draft'), findsWidgets);
    final stored = await container
        .read(assignmentRepositoryProvider)
        .getAllAssignments();
    expect(stored.single.title, 'Essay draft');
    expect(stored.single.subject, 'English');
    final cards = await container.read(kanbanRepositoryProvider).getAllCards();
    expect(cards.single.title, 'Essay draft');
    final events = await container
        .read(scheduleRepositoryProvider)
        .getAllEvents();
    expect(events.single.title, 'Essay draft');
  });

  testWidgets('groups assignments into Overdue, Today, This week, Later, Done', (
    tester,
  ) async {
    await seed('overdue', 'Overdue thing', DateTime(2026, 12, 23, 9));
    await seed('today', 'Today thing', DateTime(2026, 12, 24, 20));
    await seed('week', 'Week thing', DateTime(2026, 12, 26, 12));
    await seed('later', 'Later thing', DateTime(2027, 1, 5, 9));
    await seed(
      'done',
      'Done thing',
      DateTime(2026, 12, 21, 9),
      status: AssignmentStatus.done,
    );
    await pumpScreen(tester);

    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Overdue thing'), findsOneWidget);
    expect(find.text('Today thing'), findsOneWidget);
    expect(find.text('Week thing'), findsOneWidget);
    expect(find.text('Later thing'), findsOneWidget);
    expect(find.text('Done thing'), findsOneWidget);
  });

  testWidgets('toggling done moves the assignment into the Done group', (
    tester,
  ) async {
    await seed('a1', 'Today thing', DateTime(2026, 12, 24, 20));
    await pumpScreen(tester);
    expect(find.text('Today'), findsOneWidget);

    await tester.tap(find.byKey(const Key('assignment-toggle-a1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final stored = (await container
            .read(assignmentRepositoryProvider)
            .getAllAssignments())
        .single;
    expect(stored.status, AssignmentStatus.done);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
  });

  testWidgets('long titles truncate without overflow', (tester) async {
    await seed(
      'long',
      'A very long assignment title that goes on and on and on ' * 6,
      DateTime(2026, 12, 24, 20),
    );
    await pumpScreen(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long subjects truncate without overflow', (tester) async {
    await container.read(assignmentLinkServiceProvider).createAssignment(
          Assignment(
            id: 'longsubject',
            title: 'Quiz prep',
            subject: 'Advanced Multivariable Calculus and Analytic Geometry',
            dueDate: DateTime(2026, 12, 24, 20),
          ),
        );
    await pumpScreen(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plan session opens a prefilled time block linked to the card', (
    tester,
  ) async {
    final created = await seed('a1', 'Lab report', DateTime(2026, 12, 24, 20));
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('assignment-menu-a1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Plan session'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Study: Lab report'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final blocks = await container
        .read(timeBlockRepositoryProvider)
        .getAllBlocks();
    expect(blocks.single.title, 'Study: Lab report');
    expect(blocks.single.linkedTaskId, created.linkedKanbanCardId);
  });

  testWidgets('deleting asks for confirmation and removes projections', (
    tester,
  ) async {
    await seed('a1', 'Lab report', DateTime(2026, 12, 24, 20));
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('assignment-menu-a1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Delete assignment?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('assignment-delete-confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      await container.read(assignmentRepositoryProvider).getAllAssignments(),
      isEmpty,
    );
    expect(await container.read(kanbanRepositoryProvider).getAllCards(), isEmpty);
    expect(
      await container.read(scheduleRepositoryProvider).getAllEvents(),
      isEmpty,
    );
  });

  testWidgets('subject suggestions reuse subjects already used', (
    tester,
  ) async {
    await seed('a1', 'First', DateTime(2026, 12, 24, 20));
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('assignment-add-fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.widgetWithText(ActionChip, 'Math'), findsOneWidget);
  });
}
