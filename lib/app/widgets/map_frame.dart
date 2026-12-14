import 'package:flutter/material.dart';

/// Abgerundete Ecken für die eingebettete Google-Karte (Belal 14.12.).
///
/// Die Karte ist eine native Ansicht. Liegt eine Unschärfe darüber (Tour,
/// klebender Kopf, Tab-Leiste), legt iOS seinen Weichzeichner über das ganze
/// Rechteck der Karte und hält sich nicht an das Runden: in den Ecken standen
/// dann schwarze Quadrate. Deshalb malen wir die Ecken zusätzlich in der
/// Hintergrundfarbe darüber. Das liegt in Flutter über der Karte und deckt
/// die Ecken in jedem Fall ab.
class RoundedMapFrame extends StatelessWidget {
  const RoundedMapFrame({
    super.key,
    required this.radius,
    required this.background,
    required this.child,
    this.bottom = true,
  });

  final double radius;

  /// Farbe hinter der Kachel (Seite oder Karte), hell und dunkel passend.
  final Color background;
  final Widget child;

  /// false: nur oben rund (Karte steht oben in einer Kachel).
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    final r = Radius.circular(radius);
    final br = BorderRadius.only(topLeft: r, topRight: r, bottomLeft: bottom ? r : Radius.zero, bottomRight: bottom ? r : Radius.zero);
    return Stack(children: [
      ClipRRect(borderRadius: br, child: child),
      Positioned.fill(
        child: IgnorePointer(child: CustomPaint(painter: _CornerCaps(br: br, color: background))),
      ),
    ]);
  }
}

class _CornerCaps extends CustomPainter {
  _CornerCaps({required this.br, required this.color});
  final BorderRadius br;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outside = Path.combine(PathOperation.difference, Path()..addRect(rect), Path()..addRRect(br.toRRect(rect)));
    canvas.drawPath(outside, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _CornerCaps old) => old.color != color || old.br != br;
}
