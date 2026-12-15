import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/day_timeline.dart';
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
    final base = slotStart ??
        (event == null
            ? DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day,
                DateTime.now().hour + 1)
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
        actions: [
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
              MiniWeekStrip(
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

class MiniWeekStrip extends StatelessWidget {
  const MiniWeekStrip({
    super.key,
    required this.selectedDay,
    required this.busyDays,
    required this.onSelect,
  });

  final DateTime selectedDay;
  final Set<DateTime> busyDays;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final accent = astryx.color(AstryxColorToken.accent);
    final days = weekDays(selectedDay);
    final today = DateTime.now();
    return SizedBox(
      height: 72,
      child: Row(
        children: days.map((d) {
          final selected = isSameDay(d, selectedDay);
          final isToday = isSameDay(d, today);
          final busy = busyDays.any((b) => isSameDay(b, d));
          return Expanded(
            child: GestureDetector(
              onTap: () => onSelect(d),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _dayLabel(d),
                    style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                      fontSize: 11,
                      color: astryx.color(AstryxColorToken.textSecondary),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? accent : Colors.transparent,
                      shape: BoxShape.circle,
                      border:
                          isToday && !selected ? Border.all(color: accent) : null,
                    ),
                    child: Text(
                      '${d.day}',
                      style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                        color: selected
                            ? astryx.color(AstryxColorToken.onAccent)
                            : astryx.color(AstryxColorToken.textPrimary),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (busy)
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: selected
                            ? astryx.color(AstryxColorToken.onAccent)
                            : accent,
                        shape: BoxShape.circle,
                      ),
                    )
                  else
                    const SizedBox(height: 4),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  String _dayLabel(DateTime d) {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return labels[d.weekday - 1];
  }
}
