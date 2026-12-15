import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/day_timeline.dart';
import '../../../shared/widgets/week_strip.dart';
import '../domain/schedule_event.dart';
import 'schedule_controller.dart';
import 'widgets/event_editor_sheet.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(scheduleControllerProvider.notifier).loadAll();
    });
  }

  void _openEditor({ScheduleEvent? event, DateTime? slotStart}) {
    // Clamp: hour+1 at 23:xx would silently file the event tomorrow.
    final defaultHour = DateTime.now().hour + 1 < 24
        ? DateTime.now().hour + 1
        : 22;
    final base = slotStart ??
        (event == null
            ? DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day, defaultHour)
            : null);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => EventEditorSheet(
        event: event,
        initialStart: base,
        initialEnd: event == null
            ? base?.add(const Duration(hours: 1))
            : null,
      ),
    );
  }

  Color _categoryColor(ScheduleCategory c) {
    switch (c) {
      case ScheduleCategory.school:
        return const Color(0xFF4A90D9);
      case ScheduleCategory.work:
        return const Color(0xFF4CAF50);
      case ScheduleCategory.house:
        return const Color(0xFFFF9800);
      case ScheduleCategory.other:
        return const Color(0xFF9E9E9E);
    }
  }

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final accent = astryx.color(AstryxColorToken.accent);
    final controller = ref.watch(scheduleControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Schedule'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: () => setState(
            () => _selectedDay = _selectedDay.subtract(const Duration(days: 7)),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(
              () => _selectedDay = _selectedDay.add(const Duration(days: 7)),
            ),
          ),
          if (!isSameDay(_selectedDay, DateTime.now()))
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: () =>
                    setState(() => _selectedDay = DateTime.now()),
                child: Text(
                  'Today',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        child: const Icon(Icons.add),
      ),
      body: controller.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (events) {
          final busyDays = events
              .map((e) => DateTime(e.start.year, e.start.month, e.start.day))
              .toSet();

          return Column(
            children: [
              WeekStrip(
                selectedDay: _selectedDay,
                busyDays: busyDays,
                onSelect: (d) => setState(() => _selectedDay = d),
              ),
              DayTimeline(
                day: _selectedDay,
                items: events
                    .where((e) => isSameDay(e.start, _selectedDay))
                    .map(
                      (e) => DayTimelineItem(
                        id: e.id,
                        title: e.title,
                        start: e.start,
                        end: e.end,
                        color: _categoryColor(e.category),
                        subtitle: e.description,
                      ),
                    )
                    .toList(),
                onItemTap: (item) => _openEditor(
                  event:
                      events.where((e) => e.id == item.id).firstOrNull,
                ),
                onSlotTap: (slotStart) => _openEditor(slotStart: slotStart),
              ),
            ],
          );
        },
      ),
    );
  }
}

