import 'package:flutter/material.dart';

/// Aurora glow colors for [brightness] at [intensity].
///
/// Dark keeps the original gold-on-black glow. Light uses a soft
/// lemon-on-white glow: the aurora must never paint a dark curtain
/// under light surfaces (the chat input pill is a light surface).
List<Color> auroraColors(Brightness brightness, double intensity) {
  if (brightness == Brightness.dark) {
    return <Color>[
      const Color(0xFFFFD54F).withValues(alpha: 1.0 * intensity),
      const Color(0xFFFFC107).withValues(alpha: 0.8 * intensity),
      const Color(0xFF3C2F00).withValues(alpha: 0.4 * intensity),
      const Color(0xFF151000).withValues(alpha: 0.2 * intensity),
      Colors.transparent,
    ];
  }
  return <Color>[
    const Color(0xFFFFD54F).withValues(alpha: 0.55 * intensity),
    const Color(0xFFFBBC04).withValues(alpha: 0.35 * intensity),
    const Color(0xFFFFF3CD).withValues(alpha: 0.30 * intensity),
    const Color(0xFFFFFBE6).withValues(alpha: 0.15 * intensity),
    Colors.transparent,
  ];
}

/// Orb color for [brightness] at [intensity].
Color auroraOrbColor(Brightness brightness, double intensity) {
  return brightness == Brightness.dark
      ? const Color(0xFFFFD54F).withValues(alpha: 0.35 * intensity)
      : const Color(0xFFFBBC04).withValues(alpha: 0.18 * intensity);
}

class AuroraEffect extends StatefulWidget {
  const AuroraEffect({super.key});

  @override
  State<AuroraEffect> createState() => _AuroraEffectState();
}

class _AuroraEffectState extends State<AuroraEffect>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _intensityController;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _intensityController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
      value: 0.8,
    )..animateTo(0.45, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    _intensityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: Listenable.merge([_controller, _intensityController]),
        builder: (context, child) {
          return CustomPaint(
            painter: _AuroraPainter(
              _controller.value,
              _intensityController.value,
              brightness,
            ),
          );
        },
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.t, this.intensity, this.brightness);

  final double t;
  final double intensity;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Lemon yellow glow, centered below chatbox.
    final cx = size.width * 0.5;
    final cy = size.height * 0.55;

    final radial = RadialGradient(
      center: Alignment(cx / size.width, cy / size.height),
      radius: 0.6,
      colors: auroraColors(brightness, intensity),
      stops: const [0.0, 0.35, 0.6, 0.85, 1.0],
      tileMode: TileMode.clamp,
    ).createShader(rect);

    final glow = Paint()
      ..shader = radial
      ..style = PaintingStyle.fill;
    canvas.drawRect(rect, glow);

    final ox = size.width * 0.5;
    final oy = size.height * 0.6;
    final orb = Paint()
      ..color = auroraOrbColor(brightness, intensity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 90);
    canvas.drawCircle(Offset(ox, oy), size.width * 0.25, orb);
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.intensity != intensity ||
      oldDelegate.brightness != brightness;
}
