import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/date_utils.dart';
import '../../../schedule/domain/schedule_event.dart';

class TodayEventsList extends StatelessWidget {
  const TodayEventsList({super.key, required this.events});

  final List<ScheduleEvent> events;

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    if (events.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'No events for this day',
          style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                color: astryx.color(AstryxColorToken.textSecondary),
              ),
        ),
      );
    }
    return Column(
      children: events.map((e) {
        final color = _categoryColor(e.category);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.title,
                      style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                        fontWeight: FontWeight.w600,
                        color: astryx.color(AstryxColorToken.textPrimary),
                      ),
                    ),
                    Text(
                      formatTimeRange(e.start, e.end),
                      style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                        fontSize: 12,
                        color: astryx.color(AstryxColorToken.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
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
}