import 'package:flutter/widgets.dart';

/// Eigenes Icon-Set "dale Icons" v3 "Sticker" (Belal 13.12.: einzigartig,
/// flach, aber verspielt wie die App): kräftige gefüllte Formen, leicht
/// schräg wie die Sticker, kleine Gesichter und Funkel, dahinter ein
/// unregelmäßiger Klecks in einer zweiten Farbe. Quelle und Generator in tool/dale_icons
/// (SVG → Schrift DaleIcons.ttf). Vorderseite U+E000.., Fleck U+E100..
class DaleIcons {
  DaleIcons._();
  static const _f = 'DaleIcons';

  /// Der weiche Farbfleck zu einem dale-Symbol (null bei fremden Symbolen).
  static IconData? backOf(IconData icon) => icon.fontFamily == _f ? _backs[icon.codePoint] : null;

  static const _backs = {
    0xE000: IconData(0xE100, fontFamily: _f),
    0xE001: IconData(0xE101, fontFamily: _f),
    0xE002: IconData(0xE102, fontFamily: _f),
    0xE003: IconData(0xE103, fontFamily: _f),
    0xE004: IconData(0xE104, fontFamily: _f),
    0xE005: IconData(0xE105, fontFamily: _f),
    0xE006: IconData(0xE106, fontFamily: _f),
    0xE007: IconData(0xE107, fontFamily: _f),
    0xE008: IconData(0xE108, fontFamily: _f),
    0xE009: IconData(0xE109, fontFamily: _f),
    0xE00A: IconData(0xE10A, fontFamily: _f),
    0xE00B: IconData(0xE10B, fontFamily: _f),
    0xE00C: IconData(0xE10C, fontFamily: _f),
    0xE00D: IconData(0xE10D, fontFamily: _f),
    0xE00E: IconData(0xE10E, fontFamily: _f),
    0xE00F: IconData(0xE10F, fontFamily: _f),
    0xE010: IconData(0xE110, fontFamily: _f),
    0xE011: IconData(0xE111, fontFamily: _f),
    0xE012: IconData(0xE112, fontFamily: _f),
    0xE013: IconData(0xE113, fontFamily: _f),
    0xE014: IconData(0xE114, fontFamily: _f),
    0xE015: IconData(0xE115, fontFamily: _f),
    0xE016: IconData(0xE116, fontFamily: _f),
    0xE017: IconData(0xE117, fontFamily: _f),
    0xE018: IconData(0xE118, fontFamily: _f),
    0xE019: IconData(0xE119, fontFamily: _f),
    0xE01A: IconData(0xE11A, fontFamily: _f),
    0xE01B: IconData(0xE11B, fontFamily: _f),
    0xE01C: IconData(0xE11C, fontFamily: _f),
    0xE01D: IconData(0xE11D, fontFamily: _f),
    0xE01E: IconData(0xE11E, fontFamily: _f),
    0xE01F: IconData(0xE11F, fontFamily: _f),
    0xE020: IconData(0xE120, fontFamily: _f),
    0xE021: IconData(0xE121, fontFamily: _f),
  };

  static const cafe = IconData(0xE000, fontFamily: _f);
  static const food = IconData(0xE001, fontFamily: _f);
  static const bar = IconData(0xE002, fontFamily: _f);
  static const nightlife = IconData(0xE003, fontFamily: _f);
  static const outdoor = IconData(0xE004, fontFamily: _f);
  static const culture = IconData(0xE005, fontFamily: _f);
  static const sport = IconData(0xE006, fontFamily: _f);
  static const shopping = IconData(0xE007, fontFamily: _f);
  static const place = IconData(0xE008, fontFamily: _f);
  static const foryou = IconData(0xE009, fontFamily: _f);
  static const friends = IconData(0xE00A, fontFamily: _f);
  static const groups = IconData(0xE00B, fontFamily: _f);
  static const today = IconData(0xE00C, fontFamily: _f);
  static const alone = IconData(0xE00D, fontFamily: _f);
  static const walk = IconData(0xE00E, fontFamily: _f);
  static const car = IconData(0xE00F, fontFamily: _f);
  static const live = IconData(0xE010, fontFamily: _f);
  static const crowd = IconData(0xE011, fontFamily: _f);
  static const clock = IconData(0xE012, fontFamily: _f);
  static const camera = IconData(0xE013, fontFamily: _f);
  static const activity = IconData(0xE014, fontFamily: _f);
  static const event = IconData(0xE015, fontFamily: _f);
  static const near = IconData(0xE016, fontFamily: _f);
  static const invite = IconData(0xE017, fontFamily: _f);
  static const route = IconData(0xE018, fontFamily: _f);
  static const bell = IconData(0xE019, fontFamily: _f);
  static const chat = IconData(0xE01A, fontFamily: _f);
  static const plus = IconData(0xE01B, fontFamily: _f);
  static const map = IconData(0xE01C, fontFamily: _f);
  static const feed = IconData(0xE01D, fontFamily: _f);
  static const home = IconData(0xE01E, fontFamily: _f);
  static const discover = IconData(0xE01F, fontFamily: _f);
  static const profile = IconData(0xE020, fontFamily: _f);
  static const check = IconData(0xE021, fontFamily: _f);
}

/// Zweite Farbe für den Klecks: zu Pink passt Sonnengelb, sonst helles Beere,
/// auf Weiß (ausgewählt, dunkler Grund) ein zarter weißer Klecks.
Color daleAccent(Color c) {
  if (c.toARGB32() == 0xFFFFFFFF) return const Color(0x59FFFFFF);
  if (c.toARGB32() == 0xFFC8466E || c.toARGB32() == 0xFFE07A9A) return const Color(0xA6F2C255);
  return const Color(0x8CE07A9A);
}

/// Zeichnet ein dale-Symbol zweifarbig: Klecks in [accent] (Standard:
/// [daleAccent]), darüber die Form. Fremde Symbole wie ein normales [Icon].
class DaleIcon extends StatelessWidget {
  const DaleIcon(this.icon, {super.key, this.size, this.color, this.accent, this.semanticLabel});
  final IconData? icon;
  final double? size;
  final Color? color;
  final Color? accent;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final i = icon;
    final back = i == null ? null : DaleIcons.backOf(i);
    final front = Icon(i, size: size, color: color, semanticLabel: semanticLabel);
    if (back == null) return front;
    final c = color ?? IconTheme.of(context).color ?? const Color(0xFF111111);
    return Stack(alignment: Alignment.center, children: [
      Icon(back, size: size, color: accent ?? daleAccent(c)),
      front,
    ]);
  }
}
