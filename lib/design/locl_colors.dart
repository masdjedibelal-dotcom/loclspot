import 'package:flutter/widgets.dart';

/// Farben des Designsystems (Marke „dale“, Dez. 2026): Beere #C8466E als
/// Hauptfarbe, sonst Schwarz/Weiß, helles Beere für Chips.
/// Jede Stimmung hat eine kräftige Farbe; Text auf Pink und Violett ist weiß,
/// auf Sonne, Mint, Himmel und Hot Pink dunkel (Tinte).
class LoclColors {
  LoclColors._();

  static const pink = Color(0xFFC8466E); // Beere: Aktionen, Buttons, Live
  static const hotPink = Color(0xFFE07A9A); // helleres Beere: Story-Ringe, Akzente
  static const activity = Color(0xFF7B5CD6); // Lila: Aktivitäten auf Karte und Karten (Belal 14.12.)
  static const activitySoft = Color(0xFFEFEAFB);
  static const sun = Color(0xFFF2C255); // Kaffee, Frühstück
  static const violet = Color(0xFF7564D8); // KI, Abend, Bars
  static const mint = Color(0xFF3FB993); // Natur, Märkte, bestätigt
  static const sky = Color(0xFF4FA6E0); // Sport, Wasser

  /// dale-Verlauf (Punkt im Logo, Live-Punkt, Story-Ringe).
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF2A65A), Color(0xFFE07A9A), Color(0xFFC8466E), Color(0xFF7564D8)],
  );

  /// Dunkelmodus an/aus (Einstellungen). Neutrale Farben drehen sich um,
  /// die Stimmungsfarben bleiben gleich.
  static bool dark = false;

  static Color get ink => dark ? const Color(0xFFF5F5F5) : const Color(0xFF111111); // Text, aktive Tabs
  static Color get grey => dark ? const Color(0xFFA3A3A3) : const Color(0xFF6B6B6B); // Nebentext
  static Color get cream => dark ? const Color(0xFF1A1A1A) : const Color(0xFFF7F7F7); // Flächen
  static Color get white => dark ? const Color(0xFF0B0B0B) : const Color(0xFFFFFFFF); // Hintergrund
  static Color get lilac => dark ? const Color(0xFF232326) : const Color(0xFFF0F0F0); // weiche Buttons, Tracks
  static Color get line => dark ? const Color(0xFF262626) : const Color(0xFFEAEAEA); // Rahmen
  /// Karten, Menüs, Blätter: weiß, im Dunkelmodus dunkelgrau (Belal 14.12.: im
  /// Dunkelmodus nirgends weiße Flächen).
  static Color get card => dark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
  /// Immer weiß, z. B. Text auf Pink.
  static const pureWhite = Color(0xFFFFFFFF);

  // Helle Avatar-Hintergründe. Im Dunkelmodus gedämpft (Belal 13.12.:
  // sonst zu großer Kontrast zum schwarzen Hintergrund).
  static Color get blush => soft(const Color(0xFFFFD6E4));
  /// Eigene Chat-Nachrichten: helles Beere statt kräftigem Pink (Belal 14.12.),
  /// Text bleibt Tinte.
  static Color get myBubble => dark ? const Color(0xFF4A2231) : const Color(0xFFF9DCE6);
  static Color get butter => soft(const Color(0xFFFFF0C2));
  static Color get ice => soft(const Color(0xFFCFEFFF));
  static Color get mintLight => soft(const Color(0xFFD9F7EC));
  static Color get lavender => soft(const Color(0xFFE6DEFF));

  /// Helle Fläche: im Dunkelmodus etwas abgedunkelt, Text bleibt dunkel.
  static Color soft(Color c) => dark ? Color.lerp(c, const Color(0xFF000000), 0.3)! : c;

  /// Weiße Fläche auf Bildern oder Farbe (Pillen, Knöpfe): im Dunkelmodus
  /// hellgrau statt grellweiß.
  static Color get chip => dark ? const Color(0xFFD9D9D9) : const Color(0xFFFFFFFF);

  /// Passende Textfarbe für eine Kategorie-Fläche.
  static Color onColor(Color background) =>
      (background == pink || background == violet) ? pureWhite
          : background == ink ? white
          : const Color(0xFF111111);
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
