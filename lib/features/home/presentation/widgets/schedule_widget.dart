import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';

import '../../../schedule/domain/schedule_event.dart';
import 'mini_week_calendar.dart';
import 'today_events_list.dart';

class ScheduleWidget extends StatelessWidget {
  const ScheduleWidget({
    super.key,
    required this.selectedDay,
    required this.events,
    required this.busyDays,
    required this.onSelect,
  });

  final DateTime selectedDay;
  final List<ScheduleEvent> events;
  final Set<DateTime> busyDays;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    return AstryxCard(
      variant: AstryxCardVariant.standard,
      padding: AstryxSpacingToken.spacing4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your schedule',
            style: astryx.headingStyle(4).copyWith(
                  color: astryx.color(AstryxColorToken.textPrimary),
                ),
          ),
          const SizedBox(height: 8),
          MiniWeekCalendar(
            selectedDay: selectedDay,
            busyDays: busyDays,
            onSelect: onSelect,
          ),
          const SizedBox(height: 4),
          TodayEventsList(events: events),
        ],
      ),
    );
  }
}
