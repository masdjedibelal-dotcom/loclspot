import 'package:flutter/widgets.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

/// Wortmarke „dale“: Plus Jakarta Sans ExtraBold. Mit [glyph] steht das
/// weiche „¡“ davor (Logo „¡dale“, 15.12.2026).
class DaleWordmark extends StatelessWidget {
  const DaleWordmark({super.key, this.size = 28, this.color, this.glyph = false});
  final double size;
  final Color? color;
  final bool glyph;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontFamily: LoclType.body, fontWeight: FontWeight.w800, fontSize: size, height: 1, letterSpacing: -0.5);
    final word = Text('dale', style: base.copyWith(color: color ?? LoclColors.ink), semanticsLabel: 'dale');
    if (!glyph) return word;
    final white = color == const Color(0xFFFFFFFF);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Image.asset(white ? 'assets/brand/dale-glyph-weiss.png' : 'assets/brand/dale-glyph-beere.png',
          width: size * 1.2, height: size * 1.2, excludeFromSemantics: true),
      SizedBox(width: size * 0.02),
      word,
    ]);
  }
}

/// Das Zeichen (weiches umgedrehtes Ausrufezeichen „¡“) in Beere.
class DaleGlyph extends StatelessWidget {
  const DaleGlyph({super.key, this.size = 32});
  final double size;
  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/brand/dale-glyph-beere.png', width: size, height: size, excludeFromSemantics: true);
}
