import 'dart:math' as math;

import 'models.dart';
import 'scoring.dart';

/// Tagesplan ohne KI (Belal 16.12.: "warum ist Tag planen so schlecht und
/// nur 3?"). Der alte Regelplan hatte vier feste Zeiten, ignorierte die
/// gewählte Lust und nahm Orte nur nach grober Stimmung (ein Fitnessstudio
/// wurde zum "Spaziergang"). Jetzt:
///
/// 1. Aus Lust und Zeitraum entsteht ein Ablauf: jede gewählte Lust kommt
///    einmal vor, zur passenden Tageszeit (Brunch vormittags, Kultur am
///    Nachmittag, Essen abends, Feiern spät). Lücken füllen passende
///    Stopps (Kaffee, Draußen, Drinks), bis zu 7 Stopps.
/// 2. Für jeden Stopp der beste Ort: Bewertung und Beliebtheit zählen
///    stark, Top Spots und Orte mit Foto vorne, Geschmack zählt mit,
///    Rohnamen aus OSM ("Park, Straße / Straße") hinten, geschlossene raus,
///    Wege passend zum Verkehrsmittel.
class DayBuilder {
  DayBuilder({
    required this.spots,
    required this.from,
    required this.to,
    this.likes = const [],
    this.fine = const {},
    this.mode = 'Zu Fuß',
    DateTime? day,
    this.fit,
    this.hasPhoto,
    this.seen = const {},
    this.startLat,
    this.startLng,
    math.Random? random,
  })  : day = day ?? DateTime.now(),
        _rnd = random ?? math.Random();

  final List<LoclSpot> spots;
  final double from;
  final double to;
  final List<String> likes;

  /// "Lust/Option" → 1 (will ich) oder -1 (lieber nicht), wie im TripScreen.
  final Map<String, int> fine;
  final String mode;
  final DateTime day;

  /// Geschmack 0–10 (Taste.fitSpot).
  final double Function(LoclSpot)? fit;
  final bool Function(LoclSpot)? hasPhoto;
  final Set<String> seen;
  final double? startLat, startLng;
  final math.Random _rnd;

  /// Höchstens so viele Stopps; bei langem Zeitraum (open end) 7.
  int get maxStops => ((to - from) / 1.5).round().clamp(2, 7);

  // ---------------------------------------------------------------- Ablauf

  /// Welche Stopps die gewählte Lust bringt, in natürlicher Reihenfolge.
  List<DayStep> wanted() {
    final out = <DayStep>[];
    void add(DayStep s) {
      if (!out.contains(s)) out.add(s);
    }

    for (final l in likes) {
      switch (l) {
        case 'Brunch':
          add(DayStep.brunch);
        case 'Kaffee':
          add(DayStep.kaffee);
        case 'Gut essen':
          // Mittag nur, wenn der Tag mittags beginnt und kein Brunch dabei ist.
          if (from <= 13 && !likes.contains('Brunch')) add(DayStep.mittag);
          add(DayStep.abendessen);
        case 'Draußen':
          add(DayStep.draussen);
        case 'Kultur':
          add(DayStep.kultur);
        case 'Drinks':
          add(DayStep.drinks);
        case 'Feiern':
          add(DayStep.feiern);
        case 'Sport':
          add(DayStep.sport);
        case 'Shoppen':
          add(DayStep.shoppen);
      }
    }
    if (out.isEmpty) {
      out.addAll([DayStep.brunch, DayStep.mittag, DayStep.draussen, DayStep.kultur, DayStep.kaffee, DayStep.abendessen, DayStep.drinks]);
    }
    out.sort((a, b) => a.order.compareTo(b.order));
    return out;
  }

  /// Zeitplan: geht vom Start durch den Tag, setzt jeden Wunsch-Stopp in
  /// sein Zeitfenster und füllt Lücken. Liefert (Uhrzeit in Std., Schritt).
  List<(double, DayStep)> schedule() {
    final queue = wanted();
    final out = <(double, DayStep)>[];
    final used = <DayStep>{};
    var t = _roundUp(from);
    const gap = 0.5; // Weg zwischen zwei Stopps
    var guard = 0;
    while (t <= to - 0.75 && out.length < maxStops && guard++ < 60) {
      // Wünsche, deren Fenster schon vorbei ist, fallen weg.
      queue.removeWhere((s) => t > s.latest);
      final now = queue.where((s) => t >= s.earliest).firstOrNull;
      if (now != null) {
        queue.remove(now);
        used.add(now);
        out.add((t, now));
        t = _roundUp(t + now.hours + gap);
        continue;
      }
      // Nichts Gewünschtes passt gerade: Lücke bis zum nächsten Wunsch füllen.
      final next = queue.isEmpty ? to : queue.map((s) => s.earliest).reduce(math.min);
      final room = math.min(next, to) - t;
      final filler = DayStep.fillers.where((s) =>
          !used.contains(s) && !queue.contains(s) && t >= s.earliest && t <= s.latest && s.hours <= room + 0.01).firstOrNull;
      if (filler != null && out.length + queue.length < maxStops) {
        used.add(filler);
        out.add((t, filler));
        t = _roundUp(t + filler.hours + gap);
        continue;
      }
      if (queue.isEmpty && filler == null) {
        // Nichts mehr zu tun um diese Zeit: eine halbe Stunde weiter schauen.
        t += 0.5;
        continue;
      }
      t = queue.isEmpty ? t + 0.5 : math.max(t + 0.5, _roundUp(next));
    }
    return out;
  }

  static double _roundUp(double h) => (h * 2).ceil() / 2;

  // ---------------------------------------------------------------- Orte

  /// Fertiger Plan: Zeitplan plus je Stopp der beste passende Ort.
  List<DayPick> build() {
    final used = <String>{};
    final out = <DayPick>[];
    double? lat = startLat, lng = startLng;
    for (final (h, step) in schedule()) {
      final s = pick(step, h, used, lat, lng);
      if (s == null) continue;
      used.add(s.id);
      out.add(DayPick(hours: h, step: step, spot: s));
      if (s.lat != null && s.lng != null) {
        lat = s.lat;
        lng = s.lng;
      }
    }
    return out;
  }

  /// Wie weit ein Weg zwischen zwei Stopps sein darf, ohne zu stören.
  double get _hop => switch (mode) { 'Auto' => 8.0, 'Rad' => 3.0, _ => 1.2 };

  LoclSpot? pick(DayStep step, double h, Set<String> used, double? lat, double? lng) {
    final at = DateTime(day.year, day.month, day.day).add(Duration(minutes: (h * 60).round() + 30));
    final scored = <(double, LoclSpot)>[];
    for (final s in spots) {
      if (used.contains(s.id) || !step.fits(s, h)) continue;
      if (_avoided(step, s)) continue;
      final hours = s.info?.osmHours;
      if (hours != null && !hours.at(at).open) continue;
      var v = spotQuality(s); // 0–8, Bewertung zählt stark
      if (s.isTop) v += 2.5;
      if (hasPhoto?.call(s) ?? s.photo != null) v += 1.5;
      if (s.info?.rating == null && !s.isTop) v -= 2;
      if (looksLikeRawName(s.name)) v -= 3;
      v += (fit?.call(s) ?? 0) / 4;
      v += step.bonus(s, h);
      v += _wantedBonus(step, s);
      if (seen.contains(s.id)) v -= 0.8;
      if (lat != null && lng != null && s.lat != null && s.lng != null) {
        final d = kmBetween(lat, lng, s.lat!, s.lng!);
        v -= math.max(0, d - _hop) * (mode == 'Zu Fuß' ? 2.0 : 0.8);
      }
      scored.add((v, s));
    }
    if (scored.isEmpty) return null;
    scored.sort((a, b) => b.$1.compareTo(a.$1));
    // Etwas Abwechslung beim Neu mischen: unter den fast gleich Guten ziehen.
    final best = scored.first.$1;
    final top = scored.takeWhile((e) => e.$1 >= best - 1.2).take(4).toList();
    return top[_rnd.nextInt(top.length)].$2;
  }

  String _text(LoclSpot s) => '${s.name} ${s.info?.typeLabel ?? ''} ${s.info?.type ?? ''}'.toLowerCase();

  bool _avoided(DayStep step, LoclSpot s) {
    final t = _text(s);
    for (final e in fine.entries) {
      if (e.value != -1 || !e.key.startsWith('${step.like}/')) continue;
      final re = _fineRe[e.key.split('/').last];
      if (re != null && re.hasMatch(t)) return true;
    }
    return false;
  }

  double _wantedBonus(DayStep step, LoclSpot s) {
    final t = _text(s);
    var v = 0.0;
    for (final e in fine.entries) {
      if (e.value != 1 || !e.key.startsWith('${step.like}/')) continue;
      final re = _fineRe[e.key.split('/').last];
      if (re != null && re.hasMatch(t)) v += 3;
    }
    return v;
  }

  static final _fineRe = <String, RegExp>{
    'Italienisch': RegExp(r'ital|pizz|trattoria|osteria'),
    'Asiatisch': RegExp(r'asia|thai|vietnam|japan|sushi|chines|korea|ramen'),
    'Vegetarisch': RegExp(r'vegetar|veggie|vegan'),
    'Vegan': RegExp(r'vegan'),
    'Burger': RegExp(r'burger'),
    'Bayerisch': RegExp(r'bayer|bavar|wirtshaus|brauhaus|bräu|german|deutsch|regional'),
    'Sushi': RegExp(r'sushi'),
    'Street Food': RegExp(r'street|imbiss|food truck|kebab|döner'),
    'Fine Dining': RegExp(r'fine|gourmet|sterne'),
    'Süß': RegExp(r'pancake|waffel|konditor|cake|kuchen|patisserie'),
    'Herzhaft': RegExp(r'brunch|frühstück|breakfast|bistro'),
    'Draußen sitzen': RegExp(r'garten|terrasse|biergarten|garden'),
    'Specialty': RegExp(r'rösterei|roast|coffee|espresso'),
    'Mit Kuchen': RegExp(r'kuchen|konditor|cake|bäck|patisserie'),
    'Zum Arbeiten': RegExp(r'coffee|café|cafe'),
    'Cocktails': RegExp(r'cocktail|lounge'),
    'Wein': RegExp(r'wein|wine|vino'),
    'Craft-Bier': RegExp(r'craft|brew|bier|beer|bräu'),
    'Biergarten': RegExp(r'biergarten|beer_garden'),
    'Rooftop': RegExp(r'rooftop|dach|sky'),
    'Bar': RegExp(r'\bbar\b'),
    'Club': RegExp(r'club|disco'),
    'Techno': RegExp(r'techno|club'),
    'Live-Musik': RegExp(r'live|music|musik|jazz|konzert'),
    'Studentisch': RegExp(r'kneipe|pub|studenten'),
    'Museum': RegExp(r'museum|pinakothek|sammlung'),
    'Galerie': RegExp(r'galerie|gallery|kunst'),
    'Theater': RegExp(r'theat|bühne|kammerspiele|oper'),
    'Kino': RegExp(r'kino|cinema|filmtheater'),
    'Konzert': RegExp(r'konzert|concert|philharm|musik'),
  };
}

/// Rohname aus OSM statt echtem Namen, z. B. "Kronepark, Am Nockherberg /
/// Schmedererstraße" (Belal 16.12.): Komma oder Schrägstrich mit Straße.
bool looksLikeRawName(String name) =>
    RegExp(r'[,/]').hasMatch(name) && RegExp(r'(straße|str\.|weg|platz|allee|ring|berg)\b', caseSensitive: false).hasMatch(name) ||
    name.length > 45;

double kmBetween(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

class DayPick {
  const DayPick({required this.hours, required this.step, required this.spot});
  final double hours;
  final DayStep step;
  final LoclSpot spot;

  String get time {
    final hh = hours.floor() % 24, mm = ((hours - hours.floor()) * 60).round();
    return '${hh.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
  }
}

/// Eine Art Stopp mit Zeitfenster (Stunden, über 24 = nach Mitternacht),
/// Dauer und welche Orte passen.
enum DayStep {
  brunch('Brunch', 'Brunch', 9, 13, 1.5, 0),
  mittag('Mittagessen', 'Gut essen', 11.5, 14, 1.25, 1),
  kultur('Kultur', 'Kultur', 10, 19, 1.75, 2),
  sport('Sport', 'Sport', 9, 19, 1.5, 3),
  shoppen('Shoppen', 'Shoppen', 10.5, 18.5, 1.5, 4),
  kaffee('Kaffee', 'Kaffee', 9, 17.5, 1, 5),
  draussen('Draußen', 'Draußen', 10, 18, 1.5, 6),
  drinks('Drinks', 'Drinks', 17.5, 24, 1.25, 8),
  abendessen('Abendessen', 'Gut essen', 18, 21.5, 1.75, 7),
  // Clubs sind vor 23 Uhr leer.
  feiern('Feiern', 'Feiern', 23, 26.5, 2, 9);

  const DayStep(this.label, this.like, this.earliest, this.latest, this.hours, this.order);

  /// Wort auf der Karte (oben links im Bild).
  final String label;

  /// Zugehörige Lust im TripScreen (für "Was genau?").
  final String like;
  final double earliest, latest, hours;
  final int order;

  /// Lückenfüller in dieser Reihenfolge.
  static const fillers = [kaffee, draussen, kultur, drinks, mittag, abendessen];

  String? _sub(LoclSpot s) => tasteSub(s.info?.type, s.info?.typeLabel);

  bool _brunchy(LoclSpot s) =>
      RegExp(r'brunch|frühstück|breakfast|café|cafe|bistro|bakery|bäck', caseSensitive: false)
          .hasMatch('${s.name} ${s.info?.typeLabel ?? ''} ${s.info?.type ?? ''}');

  bool fits(LoclSpot s, double h) {
    final sub = _sub(s);
    switch (this) {
      case brunch:
        return s.category == 'cafe' && sub != 'eis' || s.category == 'food' && _brunchy(s);
      case kaffee:
        return s.category == 'cafe' && sub != 'eis';
      case mittag:
      case abendessen:
        return s.category == 'food' && !{'baeckerei', 'eis', 'cafe'}.contains(sub);
      case draussen:
        return s.category == 'outdoor' && sub != 'baden' || sub == 'biergarten' && h >= 11;
      case kultur:
        return s.category == 'culture';
      case drinks:
        return s.category == 'bar' || s.category == 'nightlife' && sub != 'club';
      case feiern:
        return s.category == 'nightlife' || s.category == 'bar' && sub == 'club';
      case sport:
        return s.category == 'sport';
      case shoppen:
        return s.category == 'shopping';
    }
  }

  /// Feinere Vorlieben je Tageszeit: tagsüber Museum, abends Bühne/Kino;
  /// Brunch lieber ein echtes Brunch-Lokal.
  double bonus(LoclSpot s, double h) {
    final sub = _sub(s);
    switch (this) {
      case brunch:
        return RegExp(r'brunch|frühstück|breakfast', caseSensitive: false).hasMatch('${s.name} ${s.info?.typeLabel ?? ''}') ? 2 : 0;
      case kultur:
        if (h >= 18) return {'buehne', 'kino'}.contains(sub) ? 2 : -2;
        return {'museum', 'galerie'}.contains(sub) ? 1.5 : 0;
      case draussen:
        return sub == 'park' ? 1 : 0;
      case feiern:
        return sub == 'club' || s.category == 'nightlife' ? 1.5 : 0;
      default:
        return 0;
    }
  }
}
