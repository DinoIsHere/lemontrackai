import 'dart:async';

import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';

import 'timeline_layout.dart';

/// One event/block rendered on the [DayTimeline].
class DayTimelineItem {
  const DayTimelineItem({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.color,
    this.accent = false,
    this.subtitle,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final Color color;
  final bool accent;
  final String? subtitle;
}

/// Tap interactions, Google-Calendar style.
typedef DayTimelineItemTap = void Function(DayTimelineItem item);
typedef DayTimelineSlotTap = void Function(DateTime hourStart);

/// A Google-Calendar-style 24h day timeline: hour ruler on the left,
/// time-positioned event cards with overlap columns, and a live now-line.
class DayTimeline extends StatefulWidget {
  const DayTimeline({
    super.key,
    required this.day,
    required this.items,
    required this.onItemTap,
    required this.onSlotTap,
    this.hourHeight = 64.0,
    this.gutterWidth = 60.0,
  });

  final DateTime day;
  final List<DayTimelineItem> items;
  final DayTimelineItemTap onItemTap;
  final DayTimelineSlotTap onSlotTap;
  final double hourHeight;
  final double gutterWidth;

  @override
  State<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends State<DayTimeline> {
  static const Color nowLine = Color(0xFFf28b82);

  late final ScrollController _scroll;
  Timer? _nowTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    final dayStart = _dayStart;
    final now = DateTime.now();
    final initial =
        now.difference(dayStart).inMinutes.clamp(0, 24 * 60).toDouble();
    // Open at (now - 1h), but never before 7:00 — Google Calendar behavior.
    final target = initial - 60 < 7 * 60 ? 7 * 60 : initial - 60;
    _scroll = ScrollController(
      initialScrollOffset: target * widget.hourHeight / 60.0,
    );
    _nowTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  DateTime get _dayStart => DateTime(widget.day.year, widget.day.month, widget.day.day);

  @override
  void didUpdateWidget(DayTimeline old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _nowTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  bool get _isToday {
    final n = DateTime.now();
    return n.year == widget.day.year &&
        n.month == widget.day.month &&
        n.day == widget.day.day;
  }

  double get _minutesNow => _isToday
      ? _now.difference(_dayStart).inMinutes.toDouble()
      : -1;

  @override
  Widget build(BuildContext context) {
    final astryx = AstryxTheme.of(context);
    final muted = astryx.color(AstryxColorToken.textSecondary);
    final railHeight = 24 * widget.hourHeight;

    final slots = layoutDayEvents(
      widget.items.map((i) => (start: i.start, end: i.end)).toList(),
      hourHeight: widget.hourHeight,
      day: _dayStart,
    );

    return Expanded(
      child: SingleChildScrollView(
        controller: _scroll,
        child: SizedBox(
          height: railHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Time gutter.
              SizedBox(
                width: widget.gutterWidth,
                child: Stack(
                  children: [
                    for (var h = 0; h <= 24; h++)
                      Positioned(
                        top: h * widget.hourHeight - 8,
                        left: 0,
                        right: 6,
                        child: Text(
                          h == 24 ? '' : (h == 0 ? '' : '$h:00'),
                          textAlign: TextAlign.right,
                          style: astryx
                              .textStyle(AstryxTypeRole.body)
                              .copyWith(fontSize: 11, color: muted),
                        ),
                      ),
                    if (_minutesNow >= 0)
                      Positioned(
                        top: _minutesNow / 60.0 * widget.hourHeight - 6,
                        left: 0,
                        right: 6,
                        child: Text(
                          '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}',
                          textAlign: TextAlign.right,
                          style: astryx
                              .textStyle(AstryxTypeRole.body)
                              .copyWith(fontSize: 11, color: nowLine),
                        ),
                      ),
                  ],
                ),
              ),
              // Rail.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final railWidth = constraints.maxWidth;
                    return Stack(
                      children: [
                        // Hour lines + slot taps.
                        for (var h = 0; h < 24; h++)
                          Positioned(
                            top: h * widget.hourHeight,
                            left: 0,
                            right: 0,
                            height: widget.hourHeight,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => widget.onSlotTap(
                                _dayStart.add(Duration(hours: h)),
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(
                                      color: astryx
                                          .color(AstryxColorToken.border)
                                          .withValues(alpha: 0.25),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // Events.
                        for (var i = 0; i < widget.items.length; i++)
                          _positionedItem(
                            astryx,
                            widget.items[i],
                            slots[i],
                            railWidth,
                          ),
                        // Now-line.
                        if (_minutesNow >= 0)
                          Positioned(
                            top: _minutesNow / 60.0 * widget.hourHeight - 1,
                            left: 0,
                            right: 0,
                            height: 2,
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: nowLine,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Expanded(child: Container(color: nowLine)),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _positionedItem(
    AstryxThemeData astryx,
    DayTimelineItem item,
    TimelineSlot slot,
    double railWidth,
  ) {
    final laneWidth = railWidth / slot.columns;
    return Positioned(
      top: slot.top + 1,
      height: slot.height - 2 < 24.0 ? 24.0 : slot.height - 2,
      left: slot.column * laneWidth + 2,
      width: laneWidth - 4,
      child: _EventCard(
        astryx: astryx,
        item: item,
        showSubtitle: slot.height > 40,
        onTap: () => widget.onItemTap(item),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.astryx,
    required this.item,
    required this.showSubtitle,
    required this.onTap,
  });

  final AstryxThemeData astryx;
  final DayTimelineItem item;
  final bool showSubtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = item.accent
        ? astryx.color(AstryxColorToken.accent).withValues(alpha: 0.22)
        : item.color.withValues(alpha: 0.28);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: item.accent
                ? astryx.color(AstryxColorToken.accent)
                : item.color,
            width: 1,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: astryx.color(AstryxColorToken.textPrimary),
              ),
            ),
            if (item.subtitle != null && showSubtitle)
              Flexible(
                child: Text(
                  item.subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                    fontSize: 10,
                    color: astryx.color(AstryxColorToken.textSecondary),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
