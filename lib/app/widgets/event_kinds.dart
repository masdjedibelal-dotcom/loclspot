import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';

/// Feine Event-Arten mit kleinem Bild (Belal 15.12.: "Führung" und "Markt"
/// sind zu grob). Abgeleitet aus Quelle-Kategorie plus Titel, damit es ohne
/// neuen Abgleich für alle Events (destination.one, dale-Tipps,
/// Ticketmaster) sofort greift.
class EventKind {
  const EventKind(this.id, this.label, this.icon, this.bg, this.fg);
  final String id;
  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;

  /// Dunkelmodus wie [placeColors]: Fläche gedämpft, Symbol dunkler.
  Color get surface => LoclColors.dark ? LoclColors.soft(bg) : bg;
  Color get ink => LoclColors.dark ? Color.lerp(fg, const Color(0xFF000000), 0.35)! : fg;

  static const weihnachten = EventKind('weihnachten', 'Weihnachtsmarkt', Icons.ac_unit_rounded, Color(0xFFFFD6DC), Color(0xFFB0323F));
  static const eis = EventKind('eis', 'Eislaufen', Icons.ice_skating_rounded, Color(0xFFD8EEFF), Color(0xFF1F5E96));
  static const festival = EventKind('festival', 'Festival', Icons.festival_rounded, Color(0xFFFFE3C7), Color(0xFFA2521A));
  static const volksfest = EventKind('volksfest', 'Volksfest & Bier', Icons.sports_bar_rounded, Color(0xFFFFF0C2), Color(0xFF8A6510));
  static const fest = EventKind('fest', 'Straßenfest', Icons.celebration_rounded, Color(0xFFFFE0F0), Color(0xFFA0365A));
  static const konzert = EventKind('konzert', 'Konzert', Icons.mic_rounded, Color(0xFFE6DEFF), Color(0xFF5B3FB0));
  static const party = EventKind('party', 'Party & Club', Icons.nightlife_rounded, Color(0xFFEBDDFF), Color(0xFF6A2FA0));
  static const sport = EventKind('sport', 'Sport', Icons.stadium_rounded, Color(0xFFD9F7EC), Color(0xFF2F6B4F));
  static const fuehrung = EventKind('fuehrung', 'Stadtführung', Icons.tour_rounded, Color(0xFFDDF2E3), Color(0xFF2F6B3C));
  static const kultur = EventKind('kultur', 'Theater & Kunst', Icons.theater_comedy_rounded, Color(0xFFE6DEFF), Color(0xFF5B3FB0));
  static const comedy = EventKind('comedy', 'Comedy', Icons.sentiment_very_satisfied_rounded, Color(0xFFFFF0C2), Color(0xFF8A6510));
  static const markt = EventKind('markt', 'Markt & Dult', Icons.storefront_rounded, Color(0xFFFFE3C7), Color(0xFFA2521A));
  static const sonst = EventKind('sonst', 'Sonstiges', Icons.event_rounded, Color(0xFFFFD6E4), Color(0xFFA0365A));

  /// Reihenfolge in der Filterzeile, wenn gleich viele Events.
  static const all = [weihnachten, eis, konzert, party, festival, volksfest, fest, sport, kultur, comedy, fuehrung, markt, sonst];

  static final _xmas = RegExp(r'weihnacht|christkind|advent|winterzauber|winterrausch|märchenbazar|maerchenbazar|christmas|feuerzangenbowle|mondschein|sternenflotte|winterworld|krippe', caseSensitive: false);
  static final _ice = RegExp(r'eiszauber|eislauf|eisstock|schlittschuh|eisbahn|eisarena', caseSensitive: false);
  static final _festival = RegExp(r'festival|schall im schilf', caseSensitive: false);
  static final _beer = RegExp(r'starkbier|oktoberfest|wiesn|frühlingsfest|fruehlingsfest|volksfest|bierfest', caseSensitive: false);
  static final _street = RegExp(r'fasching|narrisch|corso|stadtgründung|st\. ?patrick|marktfrauen|straßenfest|strassenfest|streetlife', caseSensitive: false);
  static final _tour = RegExp(r'führung|fuehrung|rundgang|stadttour|geschichte und geschichten', caseSensitive: false);
  static final _flea = RegExp(r'flohmarkt|trödel|hofflohmarkt', caseSensitive: false);

  /// Art eines Events. Titel schlägt die grobe Quell-Kategorie, weil
  /// destination.one z. B. Tollwood oder Eisbahnen als "Markt" liefert.
  static EventKind of(LoclEvent e) => ofTitle(e.title, e.category, month: e.start.month);

  /// Wie [of], nur aus Titel und Quell-Kategorie (für das Geschmacksprofil).
  static EventKind ofTitle(String t, String? category, {int? month}) {
    final c = category ?? '';
    // Dult ist Markt mit Fahrgeschäften, bleibt "Markt & Dult".
    if (t.toLowerCase().contains('dult')) return markt;
    if (_festival.hasMatch(t) || (t.toLowerCase().contains('tollwood') && c != 'konzert' && c != 'party')) return festival;
    if (_ice.hasMatch(t)) return eis;
    if (_xmas.hasMatch(t)) return weihnachten;
    if (_beer.hasMatch(t)) return volksfest;
    if (_street.hasMatch(t)) return fest;
    if (_tour.hasMatch(t) || c == 'fuehrung') return fuehrung;
    if (_flea.hasMatch(t)) return markt;
    return switch (c) {
      'konzert' => konzert,
      'party' => party,
      'sport' => sport,
      'kultur' => kultur,
      'comedy' => comedy,
      'fest' => fest,
      // Märkte im Winter sind fast immer Weihnachtsmärkte.
      'markt' => (month == 12 || month == 11) ? weihnachten : markt,
      _ => sonst,
    };
  }
}

/// Kleines rundes Bild der Art (für Chips und leere Bildkacheln).
class EventKindBadge extends StatelessWidget {
  const EventKindBadge(this.kind, {super.key, this.size = 22});
  final EventKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: kind.surface, shape: BoxShape.circle),
        child: Icon(kind.icon, size: size * 0.6, color: kind.ink),
      );
}
