import 'dart:ui';
import 'package:flutter/material.dart';
import '../locl_colors.dart';
import 'route_calm.dart';

/// Liquid Glass (Belal 14.12.): milchig durchsichtig, Hintergrund weich
/// verschwommen und etwas kräftiger in der Farbe, dazu ein glitzernder Rand
/// (Lichtkante oben links, Schimmer unten rechts) und ein leichter Glanz oben.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.padding = EdgeInsets.zero,
    this.blur = 26,
    this.milk = 0.55,
    this.lite = false,
  });

  /// Glas ohne Unschärfe (nur Milch, Glanz und Lichtkante). Für viele kleine
  /// Elemente über der Karte (Chips) oder große Flächen (Home-Blatt), damit
  /// die Karte flüssig bleibt (Belal 18.12.).
  final bool lite;
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double blur;

  /// Wie milchig (0 = klar, 1 = deckend weiß).
  final double milk;

  static final _saturate = ColorFilter.matrix(_saturation(1.5));

  static List<double> _saturation(double s) {
    const r = 0.2126, g = 0.7152, b = 0.0722;
    final i = 1 - s;
    return [
      r * i + s, g * i, b * i, 0, 0,
      r * i, g * i + s, b * i, 0, 0,
      r * i, g * i, b * i + s, 0, 0,
      0, 0, 0, 1, 0,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final dark = LoclColors.dark;
    final base = dark ? const Color(0xFF1C1C1F) : Colors.white;
    final glass = CustomPaint(
          foregroundPainter: _GlassRim(borderRadius, dark),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  base.withValues(alpha: (milk + 0.18).clamp(0, 1)),
                  base.withValues(alpha: (milk - 0.12).clamp(0, 1)),
                ],
              ),
            ),
            child: child,
          ),
        );
    if (lite) return ClipRRect(borderRadius: borderRadius, child: glass);
    // Ruckeln beim Seitenwechsel (Belal 14.12.): Die Unschärfe muss in jedem
    // Bild neu gerechnet werden. Während die Seite darunter liegt und eine
    // andere hinein-/hinausfährt, reicht ein etwas milchigeres Glas.
    return ClipRRect(
      borderRadius: borderRadius,
      // Immer derselbe Baum (nur ein/aus), damit nichts darin neu entsteht.
      child: RouteSettledBuilder(
        builder: (_, settled) => BackdropFilter(
          enabled: settled,
          filter: ImageFilter.compose(outer: _saturate, inner: ImageFilter.blur(sigmaX: blur, sigmaY: blur)),
          child: ColoredBox(color: settled ? const Color(0x00000000) : base.withValues(alpha: (milk + 0.3).clamp(0, 0.92)), child: glass),
        ),
      ),
    );
  }
}

class _GlassRim extends CustomPainter {
  _GlassRim(this.radius, this.dark);
  final BorderRadius radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = radius.toRRect(rect).deflate(0.6);
    // Glanz oben (obere 45 %).
    final sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: const Alignment(0, -0.1),
        colors: [Colors.white.withValues(alpha: dark ? 0.08 : 0.35), Colors.white.withValues(alpha: 0)],
      ).createShader(rect);
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(rect, sheen);
    canvas.restore();
    // Glitzernde Kante: hell oben links, weich in der Mitte, Schimmer unten rechts.
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.55 : 0.95),
          Colors.white.withValues(alpha: dark ? 0.08 : 0.25),
          Colors.white.withValues(alpha: dark ? 0.10 : 0.30),
          Colors.white.withValues(alpha: dark ? 0.40 : 0.85),
        ],
        stops: const [0, 0.35, 0.7, 1],
      ).createShader(rect);
    canvas.drawRRect(rr, rim);
  }

  @override
  bool shouldRepaint(covariant _GlassRim old) => old.dark != dark || old.radius != radius;
}
