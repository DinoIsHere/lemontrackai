/// Pure layout math for the day timeline: vertical positioning and greedy
/// overlap-column packing. No Flutter imports — fully unit-testable.
library;

/// The resolved position of one event on the day rail.
class TimelineSlot {
  const TimelineSlot({
    required this.top,
    required this.height,
    required this.column,
    required this.columns,
  });

  /// Offset from the top of the 24h rail, in logical pixels.
  final double top;

  /// Height in logical pixels (minimum 24, clamped at end of day).
  final double height;

  /// Which of [columns] side-by-side lanes this event occupies.
  final int column;

  /// Total lanes used by this event's overlap cluster.
  final int columns;
}

const double kMinEventHeight = 24.0;

/// Lays out events for one day.
///
/// - `top = minutesSinceMidnight / 60 * hourHeight`
/// - events crossing midnight clamp to 24:00
/// - overlapping events are packed into side-by-side columns with a greedy
///   first-free-lane pass; a cluster's [TimelineSlot.columns] is the max
///   simultaneous overlap within that cluster.
List<TimelineSlot> layoutDayEvents(
  List<({DateTime start, DateTime end})> events, {
  required double hourHeight,
  required DateTime day,
}) {
  final dayStart = DateTime(day.year, day.month, day.day);

  double minutesSinceMidnight(DateTime t) => t.difference(dayStart).inMinutes.toDouble();

  // Sort by start so lane packing is deterministic.
  final ordered = List<({DateTime start, DateTime end, int index})>.generate(
    events.length,
    (i) => (
      start: events[i].start,
      end: events[i].end,
      index: i,
    ),
  )..sort((a, b) => a.start.compareTo(b.start));

  final slots = List<TimelineSlot?>.filled(events.length, null);

  // Cluster = maximal run of events that overlap the cluster's span.
  var cluster = <({DateTime start, DateTime end, int index})>[];
  var clusterEnd = DateTime(1970);

  void flush() {
    if (cluster.isEmpty) return;
    // Greedy lane assignment: first lane whose last event ends <= this start.
    final laneEnds = <DateTime>[];
    final lanes = <int>[];
    // Lanes pack against the *rendered* end: sub-minimum events draw at
    // kMinEventHeight, so their effective footprint is longer than their
    // real end and a back-to-back neighbour would otherwise overlap them.
    final minDur = Duration(
      minutes: (kMinEventHeight / hourHeight * 60).ceil(),
    );
    for (final e in cluster) {
      final effectiveEnd = e.end.difference(e.start) < minDur
          ? e.start.add(minDur)
          : e.end;
      var lane = 0;
      while (lane < laneEnds.length && laneEnds[lane].isAfter(e.start)) {
        lane++;
      }
      if (lane == laneEnds.length) {
        laneEnds.add(effectiveEnd);
      } else {
        laneEnds[lane] = effectiveEnd;
      }
      lanes.add(lane);
    }
    final columnCount = laneEnds.length;
    for (var i = 0; i < cluster.length; i++) {
      final e = cluster[i];
      final startMin = minutesSinceMidnight(e.start).clamp(0.0, 24 * 60.0);
      final endMin = minutesSinceMidnight(e.end).clamp(0.0, 24 * 60.0);
      final top = startMin / 60.0 * hourHeight;
      var height = (endMin - startMin) / 60.0 * hourHeight;
      if (height < kMinEventHeight) height = kMinEventHeight;
      slots[e.index] = TimelineSlot(
        top: top,
        height: height,
        column: lanes[i],
        columns: columnCount,
      );
    }
    cluster = [];
    clusterEnd = DateTime(1970);
  }

  for (final e in ordered) {
    // Cluster continuity must use the rendered footprint: a sub-minimum
    // event draws taller than its real duration, so a back-to-back
    // neighbour overlaps it on screen and belongs in the same cluster.
    final minDurSpan = Duration(
      minutes: (kMinEventHeight / hourHeight * 60).ceil(),
    );
    final effectiveEnd = e.end.difference(e.start) < minDurSpan
        ? e.start.add(minDurSpan)
        : e.end;
    if (cluster.isNotEmpty && e.start.isBefore(clusterEnd)) {
      cluster.add(e);
      if (effectiveEnd.isAfter(clusterEnd)) clusterEnd = effectiveEnd;
    } else {
      flush();
      cluster = [e];
      clusterEnd = effectiveEnd;
    }
  }
  flush();

  return List.generate(events.length, (i) => slots[i]!);
}
