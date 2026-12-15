import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';

import '../../core/utils/date_utils.dart';

/// The week strip under schedule/timeblock app bars: 7 day chips with
/// selected/today states and a dot for days that have anything scheduled.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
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
