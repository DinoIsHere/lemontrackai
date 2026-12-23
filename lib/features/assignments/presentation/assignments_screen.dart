import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../timeblock/presentation/widgets/time_block_editor_sheet.dart';
import '../domain/assignment.dart';
import '../domain/assignment_reminder.dart';
import 'assignment_controller.dart';
import 'widgets/assignment_editor_sheet.dart';

class AssignmentsScreen extends ConsumerWidget {
  const AssignmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(assignmentControllerProvider);
    final now = ref.watch(assignmentClockProvider)();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Assignments')),
      floatingActionButton: FloatingActionButton(
        key: const Key('assignment-add-fab'),
        onPressed: () => showAssignmentEditor(context),
        child: const Icon(Icons.add),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (assignments) {
          final buckets = AssignmentBuckets.from(assignments, now);
          if (buckets.isEmpty) {
            return Center(
              child: Text(
                'No assignments yet',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }
          final sections = <(String, List<Assignment>)>[
            ('Overdue', buckets.overdue),
            ('Today', buckets.today),
            ('This week', buckets.thisWeek),
            ('Later', buckets.later),
            ('Done', buckets.done),
          ].where((s) => s.$2.isNotEmpty).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              for (final section in sections) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 6),
                  child: Text(
                    section.$1,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final assignment in section.$2)
                  _AssignmentTile(assignment: assignment, now: now),
              ],
            ],
          );
        },
      ),
    );
  }
}

void showAssignmentEditor(
  BuildContext context, {
  Assignment? assignment,
  DateTime? initialDueDate,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => AssignmentEditorSheet(
      assignment: assignment,
      initialDueDate: initialDueDate,
    ),
  );
}

class _AssignmentTile extends ConsumerWidget {
  const _AssignmentTile({required this.assignment, required this.now});

  final Assignment assignment;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDone = assignment.status == AssignmentStatus.done;
    final overdue = isOverdue(assignment, now);
    final dueColor = overdue ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showAssignmentEditor(context, assignment: assignment),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    assignment.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      assignment.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        decoration:
                            isDone ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatDueLabel(assignment, now),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: dueColor),
                    ),
                  ],
                ),
              ),
              if (isReminderWindow(assignment, now))
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                ),
              IconButton(
                key: Key('assignment-toggle-${assignment.id}'),
                tooltip: isDone ? 'Mark pending' : 'Mark done',
                icon: Icon(
                  isDone ? Icons.undo : Icons.check_circle_outline,
                ),
                onPressed: () => ref
                    .read(assignmentControllerProvider.notifier)
                    .setStatus(
                      assignment,
                      isDone
                          ? AssignmentStatus.pending
                          : AssignmentStatus.done,
                    ),
              ),
              PopupMenuButton<String>(
                key: Key('assignment-menu-${assignment.id}'),
                tooltip: 'Assignment actions',
                onSelected: (action) => _onAction(context, ref, action),
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'plan', child: Text('Plan session')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    switch (action) {
      case 'edit':
        showAssignmentEditor(context, assignment: assignment);
      case 'plan':
        final start = assignment.dueDate.subtract(const Duration(hours: 2));
        final end = assignment.dueDate.subtract(const Duration(minutes: 30));
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (context) => TimeBlockEditorSheet(
            initialTitle: 'Study: ${assignment.title}',
            initialStart: start,
            initialEnd: end,
            linkedTaskId: assignment.linkedKanbanCardId,
          ),
        );
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete assignment?'),
            content: const Text(
              'This also removes its linked calendar event and kanban card.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                key: const Key('assignment-delete-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await ref
              .read(assignmentControllerProvider.notifier)
              .deleteAssignment(assignment.id);
        }
    }
  }
}
