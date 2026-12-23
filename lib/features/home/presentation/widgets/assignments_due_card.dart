import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../assignments/domain/assignment.dart';
import '../../../assignments/domain/assignment_reminder.dart';
import '../../../assignments/presentation/assignment_controller.dart';
import '../../../../providers/notifications_provider.dart';

class AssignmentsDueCard extends ConsumerWidget {
  const AssignmentsDueCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assignments =
        ref.watch(assignmentControllerProvider).valueOrNull ??
        const <Assignment>[];
    final settings = ref.watch(notificationsProvider);
    final now = ref.watch(assignmentClockProvider)();
    final theme = Theme.of(context);

    final buckets = AssignmentBuckets.from(assignments, now);
    final upcoming = <Assignment>[
      ...buckets.overdue,
      ...buckets.today,
      ...buckets.thisWeek,
    ];
    if (upcoming.isEmpty) return const SizedBox.shrink();

    final shown = upcoming.take(3).toList();
    final reminders = upcomingReminders(assignments, now);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Assignments',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pushNamed('/assignments'),
                  child: const Text('View all'),
                ),
              ],
            ),
            if (settings.remindersEnabled && reminders.isNotEmpty)
              Container(
                key: const Key('assignments-reminder-row'),
                width: double.infinity,
                margin: const EdgeInsets.only(right: 4, bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      size: 16,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Due soon: ${reminders.first.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onTertiaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            for (final a in shown)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 8,
                      color: isOverdue(a, now)
                          ? theme.colorScheme.error
                          : isDueToday(a, now)
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${a.subject} · ${formatDueLabel(a, now)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
