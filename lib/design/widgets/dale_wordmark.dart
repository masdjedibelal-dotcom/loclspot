import 'package:flutter/widgets.dart';
import '../locl_colors.dart';
import 'dale_logo_paths.dart';

/// Das Markenlogo „¡dale“ als Vektor (Belal 15.12.2026: Icon C + Schriftzug 4).
/// Zeichen „¡“ in Beere, Wort in Bricolage Grotesque ExtraBold (opsz 96) als
/// Pfad, also unabhängig von installierten Schriften und gestochen scharf.
///
/// [size] ist die Höhe des ganzen Logos (Punkt-Oberkante des „d“ bis
/// Tropfen-Unterkante). [color] färbt das Wort (Standard: Tinte, im
/// Dunkelmodus hell). Bei Weiß wird auch das Zeichen weiß, etwa auf Beere.
class DaleWordmark extends StatelessWidget {
  const DaleWordmark({super.key, this.size = 28, this.color, this.glyphColor});
  final double size;
  final Color? color;
  final Color? glyphColor;

  @override
  Widget build(BuildContext context) {
    final word = color ?? LoclColors.ink;
    final glyph = glyphColor ?? (word == const Color(0xFFFFFFFF) ? word : LoclColors.pink);
    return Semantics(
      label: 'dale',
      image: true,
      child: SizedBox(
        width: size * daleLogoAspect,
        height: size,
        child: CustomPaint(painter: _DaleLogoPainter(word, glyph, withWord: true)),
      ),
    );
  }
}

/// Nur das Zeichen „¡“ (weiches umgedrehtes Ausrufezeichen) als Vektor, in
/// einem quadratischen Feld [size]×[size]; das Zeichen ist 72 % so hoch
/// (wie das bisherige PNG, damit alle Stellen gleich bleiben).
class DaleGlyph extends StatelessWidget {
  const DaleGlyph({super.key, this.size = 32, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _DaleLogoPainter(const Color(0x00000000), color ?? LoclColors.pink, withWord: false)),
        ),
      );
}

class _DaleLogoPainter extends CustomPainter {
  _DaleLogoPainter(this.word, this.glyph, {required this.withWord});
  final Color word;
  final Color glyph;
  final bool withWord;

  static final _drop = daleDropPath();
  static final _word = daleWordPath();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (withWord) {
      canvas.scale(size.height);
    } else {
      // Zeichen allein: y 0.1826..1.0, x 0..daleGlyphWidth im Logo-Raster.
      const top = 0.18260, span = 1 - top;
      final k = size.height * 0.72 / span;
      canvas.translate((size.width - daleGlyphWidth * k) / 2, (size.height - span * k) / 2 - top * k);
      canvas.scale(k);
    }
    final g = Paint()
      ..color = glyph
      ..isAntiAlias = true;
    canvas.drawCircle(daleDotCenter, daleDotRadius, g);
    canvas.drawPath(_drop, g);
    // Weiche Spitze wie im Entwurf: Tropfen zusätzlich mit runder Kontur.
    canvas.drawPath(
        _drop,
        Paint()
          ..color = glyph
          ..style = PaintingStyle.stroke
          ..strokeWidth = daleGlyphStroke
          ..strokeJoin = StrokeJoin.round
          ..isAntiAlias = true);
    if (withWord) {
      canvas.drawPath(_word, Paint()..color = word..isAntiAlias = true);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DaleLogoPainter old) => old.word != word || old.glyph != glyph || old.withWord != withWord;
}
