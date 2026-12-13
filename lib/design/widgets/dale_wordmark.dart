import 'package:flutter/widgets.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

/// Wortmarke „dale.“: Plus Jakarta Sans ExtraBold, der Punkt in Beere.
class DaleWordmark extends StatelessWidget {
  const DaleWordmark({super.key, this.size = 28, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontFamily: LoclType.body, fontWeight: FontWeight.w800, fontSize: size, height: 1, letterSpacing: -0.5);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: 'dale', style: base.copyWith(color: color ?? LoclColors.ink)),
        TextSpan(text: '.', style: base.copyWith(color: LoclColors.pink)),
      ]),
      semanticsLabel: 'dale',
    );
  }
}

/// Das Zeichen (d als Pin mit Punkt) in Beere.
class DaleGlyph extends StatelessWidget {
  const DaleGlyph({super.key, this.size = 32});
  final double size;
  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/brand/dale-glyph-beere.png', width: size, height: size, excludeFromSemantics: true);
}
