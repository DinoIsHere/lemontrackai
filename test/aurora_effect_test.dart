import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/home/presentation/widgets/aurora_effect.dart';

void main() {
  test('light aurora glow is all light (never a dark curtain)', () {
    for (final color in auroraColors(Brightness.light, 0.45).take(4)) {
      expect(
        color.computeLuminance(),
        greaterThan(0.5),
        reason: 'light aurora stop $color must be light',
      );
    }
    expect(
      auroraOrbColor(Brightness.light, 0.45).computeLuminance(),
      greaterThan(0.5),
    );
  });

  test('dark aurora keeps its gold-on-black depth', () {
    final lums = auroraColors(Brightness.dark, 0.45)
        .take(4)
        .map((c) => c.computeLuminance())
        .toList();
    expect(lums.reduce((a, b) => a < b ? a : b), lessThan(0.1));
    expect(lums.reduce((a, b) => a > b ? a : b), greaterThan(0.5));
  });
}
