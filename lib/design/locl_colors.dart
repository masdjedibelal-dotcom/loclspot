import 'package:flutter/widgets.dart';

/// Farben des locl-Designsystems (Prototyp Dez. 2026).
/// Jede Stimmung hat eine kräftige Farbe; Text auf Pink und Violett ist weiß,
/// auf Sonne, Mint, Himmel und Hot Pink dunkel (Tinte).
class LoclColors {
  LoclColors._();

  static const pink = Color(0xFFE8175D); // Aktionen, Buttons
  static const hotPink = Color(0xFFFF3D7F); // Story-Ringe, Akzente
  static const sun = Color(0xFFFFC83D); // Kaffee, Frühstück
  static const violet = Color(0xFF7B5CFF); // KI, Abend, Bars
  static const mint = Color(0xFF22C79A); // Natur, Märkte, bestätigt
  static const sky = Color(0xFF3DB4FF); // Sport, Wasser

  /// Dunkelmodus an/aus (Einstellungen). Neutrale Farben drehen sich um,
  /// die Stimmungsfarben bleiben gleich.
  static bool dark = false;

  static Color get ink => dark ? const Color(0xFFF4F0FA) : const Color(0xFF1B1230); // Text, aktive Tabs
  static Color get grey => dark ? const Color(0xFFA9A2B8) : const Color(0xFF5F5870); // Nebentext
  static Color get cream => dark ? const Color(0xFF221A33) : const Color(0xFFFFF4EC); // Flächen
  static Color get white => dark ? const Color(0xFF130D20) : const Color(0xFFFFFFFF); // Hintergrund
  static Color get lilac => dark ? const Color(0xFF2A2140) : const Color(0xFFF1ECF6); // weiche Buttons, Tracks
  static Color get line => dark ? const Color(0xFF2F2645) : const Color(0xFFECE6F2); // Rahmen
  /// Immer weiß, z. B. Text auf Pink.
  static const pureWhite = Color(0xFFFFFFFF);

  // Helle Avatar-Hintergründe
  static const blush = Color(0xFFFFD6E4);
  static const butter = Color(0xFFFFF0C2);
  static const ice = Color(0xFFCFEFFF);
  static const mintLight = Color(0xFFD9F7EC);
  static const lavender = Color(0xFFE6DEFF);

  /// Passende Textfarbe für eine Kategorie-Fläche.
  static Color onColor(Color background) =>
      (background == pink || background == violet) ? pureWhite
          : background == ink ? white
          : const Color(0xFF1B1230);
}

/// Stimmung bzw. Kategorie eines Spots, steuert die Farbe der Kachel.
enum LoclMood {
  coffee(LoclColors.sun),
  evening(LoclColors.violet),
  nature(LoclColors.mint),
  sport(LoclColors.sky),
  food(LoclColors.hotPink);

  const LoclMood(this.color);
  final Color color;
  Color get onColor => LoclColors.onColor(color);
}
