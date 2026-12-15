import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/shared/widgets/timeline_layout.dart';

DateTime _at(int day, int hour, int minute) => DateTime(2026, 12, day, hour, minute);

void main() {
  group('layoutDayEvents', () {
    test('single event 9:00-10:00 positions at its hour (hourHeight 64)', () {
      final slots = layoutDayEvents([
        (start: _at(15, 9, 0), end: _at(15, 10, 0)),
      ], hourHeight: 64, day: _at(15, 0, 0));

      expect(slots, hasLength(1));
      expect(slots.first.top, closeTo(9 * 64.0, 0.1));
      expect(slots.first.height, closeTo(64.0, 0.1));
      expect(slots.first.column, 0);
      expect(slots.first.columns, 1);
    });

    test('two overlapping events split into 2 distinct columns', () {
      final slots = layoutDayEvents([
        (start: _at(15, 9, 0), end: _at(15, 11, 0)),
        (start: _at(15, 9, 30), end: _at(15, 10, 30)),
      ], hourHeight: 64, day: _at(15, 0, 0));

      expect(slots, hasLength(2));
      expect(slots.first.columns, 2);
      expect(slots.last.columns, 2);
      expect(slots.first.column, isNot(slots.last.column));
    });

    test('three events with 2-wide overlap pack into 2 columns and reuse lanes', () {
      final slots = layoutDayEvents([
        (start: _at(15, 9, 0), end: _at(15, 10, 0)),
        (start: _at(15, 9, 30), end: _at(15, 10, 30)),
        (start: _at(15, 10, 0), end: _at(15, 11, 0)),
      ], hourHeight: 64, day: _at(15, 0, 0));

      expect(slots, hasLength(3));
      // Max simultaneous overlap is 2, so no cluster needs 3 columns.
      expect(slots.map((s) => s.columns).toSet(), {2});
      // No two cards sharing a column may overlap in time.
      for (final col in {0, 1}) {
        final inColumn = slots.where((s) => s.column == col).toList()
          ..sort((a, b) => a.top.compareTo(b.top));
        for (var i = 1; i < inColumn.length; i++) {
          expect(
            inColumn[i].top,
            greaterThanOrEqualTo(
                inColumn[i - 1].top + inColumn[i - 1].height - 0.1),
          );
        }
      }
    });

    test('midnight-crossing event clamps to end of day', () {
      final slots = layoutDayEvents([
        (start: _at(15, 23, 30), end: _at(16, 0, 30)),
      ], hourHeight: 64, day: _at(15, 0, 0));

      expect(slots.first.top, closeTo(23.5 * 64.0, 0.1));
      expect(slots.first.height, closeTo(0.5 * 64.0, 0.1)); // clamped at 24:00
      expect(slots.first.height, greaterThanOrEqualTo(24.0)); // min height
    });

    test('early event (before 7:00) keeps its true offset', () {
      final slots = layoutDayEvents([
        (start: _at(15, 5, 0), end: _at(15, 6, 0)),
      ], hourHeight: 64, day: _at(15, 0, 0));

      expect(slots.first.top, closeTo(5 * 64.0, 0.1));
      expect(slots.first.top, greaterThanOrEqualTo(0));
    });


    test('back-to-back 15-minute events do not share a lane (rendered cards overlap)', () {
      final slots = layoutDayEvents([
        (start: _at(15, 9, 0), end: _at(15, 9, 15)),
        (start: _at(15, 9, 15), end: _at(15, 9, 30)),
      ], hourHeight: 64, day: _at(15, 0, 0));

      expect(slots, hasLength(2));
      // Both drawn at the 24px minimum; same lane would overlap visually.
      expect(slots[0].column, isNot(slots[1].column));
      expect(slots[0].columns, 2);
      expect(slots[1].columns, 2);
    });

    test('explicit day parameter anchors offsets (M5)', () {
      final slots = layoutDayEvents(
        [(start: _at(15, 23, 30), end: _at(16, 0, 30))],
        hourHeight: 64,
        day: _at(15, 0, 0),
      );
      expect(slots.first.top, closeTo(23.5 * 64.0, 0.1));
    });

    test('event shorter than 24px gets the minimum height', () {
      final slots = layoutDayEvents([
        (start: _at(15, 12, 0), end: _at(15, 12, 10)),
      ], hourHeight: 64, day: _at(15, 0, 0));

      expect(slots.first.height, closeTo(24.0, 0.1));
    });
  });
}
