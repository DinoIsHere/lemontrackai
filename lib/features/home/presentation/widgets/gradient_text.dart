import 'package:flutter/material.dart';

/// Text painted with the Gemini greeting gradient
/// (#4285f4 → #9b72cb → #d96570, spec 2026-12-15).
class GradientText extends StatelessWidget {
  const GradientText({
    super.key,
    required this.text,
    this.style,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  static const List<Color> geminiGradient = <Color>[
    Color(0xFF4285f4),
    Color(0xFF9b72cb),
    Color(0xFFd96570),
  ];

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => const LinearGradient(
        colors: geminiGradient,
      ).createShader(
        Rect.fromLTWH(0, 0, bounds.width, bounds.height),
      ),
      child: Text(
        text,
        style: style,
        textAlign: textAlign,
      ),
    );
  }
}
