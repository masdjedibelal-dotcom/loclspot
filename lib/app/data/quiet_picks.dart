import 'models.dart';

/// Was Home zeigt, wenn wenig los ist (Belal 14.12. abends, "ja bau das so"):
/// Top Spots als Mix aus jeder Kategorie, nur was jetzt offen ist und noch
/// mindestens eine Stunde offen bleibt, gewichtet nach Tageszeit. Dazu 2–3
/// dale-Listen, die gerade passen, und Aktivitäts-Ideen.
///
/// Alles hier ist reine Logik ohne Flutter, damit es sich testen lässt.

enum DaySlot { morning, noon, afternoon, evening, late }

/// Aktuelles Wetter (über die Edge Function "weather", Daten vom DWD).
class Weather {
  const Weather({this.temp, this.rain = false, this.sunny = false, this.cold = false});
  final double? temp;
  final bool rain;
  final bool sunny;
  final bool cold;

  /// Schön draußen: Sonne und mindestens 15 Grad.
  bool get nice => sunny && (temp ?? 0) >= 15;

  /// Lieber drinnen: Regen/Schnee oder unter 6 Grad.
  bool get inside => rain || cold;

  factory Weather.fromJson(Map<String, dynamic> j) => Weather(
        temp: (j['temp'] as num?)?.toDouble(),
        rain: j['rain'] == true,
        sunny: j['sunny'] == true,
        cold: j['cold'] == true,
      );
}

/// Draußen-Ort (Park, Biergarten, See …). Sauna, Bad und Spa zählen als drinnen.
bool isOutside(LoclSpot s) {
  final t = s.info?.type ?? '';
  if (const {'spa', 'sauna', 'public_bath', 'wellness_center', 'swimming_pool', 'ice_skating_rink'}.contains(t)) return false;
  return s.category == 'outdoor' || const {'beer_garden', 'golf_course', 'miniature_golf_course', 'tennis_court', 'athletic_field', 'skateboard_park'}.contains(t);
}

/// Wetter-Zuschlag (-4 … +1.5): bei Regen/Kälte nach drinnen, bei Sonne raus.
double weatherWeight(LoclSpot s, Weather? w) {
  if (w == null) return 0;
  final out = isOutside(s);
  final t = s.info?.type ?? '';
  if (w.inside) {
    if (out) return w.rain ? -4 : -1.5; // Regen: draußen fällt ganz weg
    if (const {'spa', 'sauna', 'public_bath', 'movie_theater', 'museum', 'art_museum', 'climbing_gym', 'bowling_alley', 'escape_room'}.contains(t)) return 1;
    return 0;
  }
  if (w.nice) {
    if (out) return 1.5;
    if (const {'movie_theater', 'bowling_alley', 'escape_room', 'sauna', 'spa'}.contains(t)) return -0.5;
  }
  return 0;
}

DaySlot daySlot(DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 11) return DaySlot.morning;
  if (h >= 11 && h < 14) return DaySlot.noon;
  if (h >= 14 && h < 18) return DaySlot.afternoon;
  if (h >= 18 && h < 22) return DaySlot.evening;
  return DaySlot.late;
}

/// Die Kategorien des Mixes. Bar und Club zählen zusammen als "Drinks".
const quietKinds = ['cafe', 'outdoor', 'bar', 'culture', 'sport', 'food'];

String quietKind(LoclSpot s) => switch (s.category) {
      'nightlife' => 'bar',
      final c => c,
    };

const _stageTypes = {'comedy_club', 'performing_arts_theater', 'movie_theater', 'opera_house', 'concert_hall', 'live_music_venue', 'jazz_club'};

bool _isStage(LoclSpot s) => _stageTypes.contains(s.info?.type);

/// Parks, Plätze und Sehenswürdigkeiten (Belal 15.12.: "wir sind kein
/// Touristenführer"): Essen, Drinks und Aktivitäten sind spannender, vor
/// allem im Winter (November bis März). Biergärten, Bäder, Eisbahn,
/// Aussichtsturm, Museen und Bühnen zählen nicht dazu.
bool isSightseeing(LoclSpot s) {
  final t = s.info?.type ?? '';
  if (s.category == 'outdoor') return !const {'beer_garden', 'observation_deck', 'ice_skating_rink', 'swimming_pool', 'zoo', 'botanical_garden'}.contains(t);
  return const {'tourist_attraction', 'church', 'monument', 'historical_landmark', 'historical_place', 'cultural_landmark', 'plaza', 'castle'}.contains(t);
}

double sightseeingWeight(LoclSpot s, DateTime now) {
  if (!isSightseeing(s)) return 0;
  final winter = now.month >= 11 || now.month <= 3;
  return winter ? -2 : -0.75;
}

/// Wie gut eine Art zur Tageszeit passt (-2 … +2). Morgens Kaffee und
/// Frühstück, mittags Essen und Draußen, nachmittags Kultur und Parks,
/// abends Bars und Live-Musik.
double slotWeight(LoclSpot s, DaySlot slot) {
  final k = quietKind(s);
  final t = s.info?.type ?? '';
  final stage = _isStage(s);
  final club = s.category == 'nightlife';
  switch (slot) {
    case DaySlot.morning:
      if (k == 'cafe') return t == 'brunch_restaurant' || t == 'breakfast_restaurant' ? 2.5 : 2;
      if (k == 'outdoor') return 0.5;
      if (k == 'sport') return 0.5;
      if (k == 'culture') return stage ? -2 : 0;
      if (k == 'bar') return -2;
      return -0.5; // Essen
    case DaySlot.noon:
      if (k == 'food') return 2;
      if (k == 'outdoor') return 1.5;
      if (k == 'cafe') return 1;
      if (k == 'culture') return stage ? -1.5 : 0.5;
      if (k == 'sport') return 0;
      return -1.5;
    case DaySlot.afternoon:
      if (k == 'culture') return stage ? 0 : 2;
      if (k == 'outdoor') return 1.5;
      if (k == 'cafe') return 1;
      if (k == 'sport') return 1;
      if (k == 'food') return 0;
      return club ? -2 : -0.5;
    case DaySlot.evening:
      if (k == 'bar') return club ? 0.5 : 2;
      if (stage) return 2;
      if (k == 'food') return 1.5;
      if (k == 'sport') return 0.5;
      if (k == 'culture') return -1;
      if (k == 'cafe') return -1.5;
      return -1; // Draußen
    case DaySlot.late:
      if (k == 'bar') return 2;
      if (t == 'live_music_venue' || t == 'jazz_club') return 2;
      if (k == 'food') return 0.5;
      return -2;
  }
}

/// Minuten, die der Ort ab [now] noch offen ist. null = gerade zu oder
/// unbekannt. 24 Stunden offen = 1440.
///
/// Quelle: Googles nächste Schließ-/Öffnungszeit aus place-details (seit
/// 14.12. auch in der Karten-Stufe). Fehlen die Zeiten (ältere Antwort, Ort
/// ohne Angaben), gilt eine vorsichtige Faustregel je Art.
int? openMinutesLeft(LoclSpot s, DateTime now) {
  final i = s.info;
  if (i == null) return null;
  final close = i.closesAt?.toLocal(), open = i.opensAt?.toLocal();
  if (close != null) {
    // Offen, wenn die nächste Öffnung erst nach der Schließung kommt (oder
    // schon vorbei ist) und die Schließung noch bevorsteht.
    if (!close.isAfter(now)) return null;
    if (open != null && open.isAfter(now) && open.isBefore(close)) return null;
    return close.difference(now).inMinutes;
  }
  if (i.openNow == true && i.opensAt == null && i.hoursKnown) return 1440; // rund um die Uhr
  if (i.openNow == false && i.fetchedAt != null && now.difference(i.fetchedAt!).inMinutes < 60) return null;
  if (open != null && open.isAfter(now)) return null;
  return _typicalMinutesLeft(s, now);
}

/// Faustregel, wenn Google keine Zeiten liefert: übliche Öffnungszeiten je Art.
int? _typicalMinutesLeft(LoclSpot s, DateTime now) {
  final t = s.info?.type ?? '';
  final (from, to) = switch (quietKind(s)) {
    'cafe' => (8, 18),
    'bar' => s.category == 'nightlife' ? (22, 29) : (17, 25),
    'food' => (11, 23),
    'culture' => _isStage(s) ? (18, 23) : (10, 18),
    'sport' => (9, 22),
    'outdoor' => t == 'beer_garden' ? (11, 22) : t == 'sauna' || t == 'spa' || t == 'public_bath' ? (10, 22) : (7, 20),
    _ => (10, 18),
  };
  var h = now.hour + now.minute / 60;
  if (h < 5 && to > 24) h += 24;
  if (h < from || h >= to) return null;
  return ((to - h) * 60).round();
}

/// Offen und bleibt es noch mindestens [minutes] Minuten.
bool openFor(LoclSpot s, DateTime now, {int minutes = 60}) => (openMinutesLeft(s, now) ?? 0) >= minutes;

/// Nur gute Orte (Belal 15.12.: "wie die Top Spots bei Entdecken, gute
/// Locations mit hohen Bewertungen"). Mindestens 4,3 Sterne bei 100
/// Stimmen, dazu ein Bayes-Mittel ab 4,2, damit 4,3 bei 100 Stimmen nicht
/// reicht, 4,5 bei 500 aber schon. Die Sterne kommen live aus der
/// Karten-Abfrage, die Home ohnehin macht (keine Extra-Kosten, nichts
/// gespeichert); bei OSM-Orten aus unserer eigenen Schätzung "fame"
/// (fame 0 fällt raus). Sonstiges ("other") nie.
bool isGoodPlace(LoclSpot s) {
  if (s.category == 'other') return false;
  if (s.isTop) return true;
  final r = s.info?.rating;
  final v = s.info?.ratingCount ?? 0;
  if (r == null || r < 4.3 || v < 100) return false;
  return (v * r + 150 * 4.0) / (v + 150) >= 4.2;
}

/// Top Spots bei wenig Leben: aus jeder Kategorie die 1–2 besten
/// (destinationScore), nur was noch mindestens eine Stunde offen hat.
/// Kategorien, die zur Tageszeit passen, bekommen 2 Plätze und stehen vorne,
/// die anderen einen; danach füllen weitere offene Orte auf. Was bald
/// schließt (unter 2 Std.), rutscht nach hinten.
///
/// [base] ersetzt die eigene Güte (destinationScore), z. B. durch den Rang
/// aus den Top Spots in Entdecken. [allowLook]: auch Parks/Plätze, die sonst
/// Leben brauchen (bei den Top Spots sind das nur große, bekannte).
List<LoclSpot> quietTopSpots(Iterable<LoclSpot> pool, DateTime now,
    {int max = 10, Set<String> skip = const {}, Weather? weather, double Function(LoclSpot)? base, bool allowLook = false}) {
  final slot = daySlot(now);
  // Tageszeit und Wetter zusammen (Belal 14.12.: nicht nur Zeit, auch Wetter).
  double fit(LoclSpot s) => slotWeight(s, slot) + weatherWeight(s, weather) + sightseeingWeight(s, now);
  double score(LoclSpot s) {
    final left = openMinutesLeft(s, now) ?? 0;
    return (base ?? destinationScore)(s) + fit(s) * 2 - (left < 120 ? 3 : 0);
  }

  final byKind = <String, List<LoclSpot>>{};
  final seen = <String>{};
  for (final s in pool) {
    if (!seen.add(s.id)) continue;
    if (skip.contains(s.id) || !s.hasName || s.isJunk || s.isVenue || (s.needsLife && !allowLook) || !isGoodPlace(s)) continue;
    if (!openFor(s, now)) continue;
    final k = quietKind(s);
    if (!quietKinds.contains(k)) continue;
    // Was zur Uhrzeit oder zum Wetter gar nicht passt (Club am Morgen,
    // Park im Regen), bleibt draußen.
    if (fit(s) <= -2) continue;
    byKind.putIfAbsent(k, () => []).add(s);
  }
  for (final l in byKind.values) {
    l.sort((a, b) => score(b).compareTo(score(a)));
  }
  // Kategorien nach Passung zur Uhrzeit, dann nach ihrem besten Ort.
  double kindFit(String k) => byKind[k]!.isEmpty ? -99 : fit(byKind[k]!.first) * 10 + score(byKind[k]!.first);
  final kinds = byKind.keys.toList()..sort((a, b) => kindFit(b).compareTo(kindFit(a)));
  // Passt eine Art gerade kaum (Park im Winter, Kirche am Abend), bekommt sie
  // keinen festen Platz und füllt nur noch auf.
  final take = {for (final k in kinds) k: fit(byKind[k]!.first) >= 1.5 ? 2 : fit(byKind[k]!.first) < -1 ? 0 : 1};
  // Reihum: erst der Beste jeder Kategorie, dann der Zweite der passenden.
  final out = <LoclSpot>[];
  for (var round = 0; round < 2; round++) {
    for (final k in kinds) {
      if (round < take[k]! && round < byKind[k]!.length) out.add(byKind[k]![round]);
    }
  }
  // Gibt die Gegend weniger Kategorien her, füllen die nächstbesten offenen
  // Orte auf (hinter dem Mix), damit Home nicht leer wirkt.
  if (out.length < max) {
    final rest = [for (final k in kinds) ...byKind[k]!.where((s) => !out.contains(s))]..sort((a, b) => score(b).compareTo(score(a)));
    out.addAll(rest.take(max - out.length));
  }
  // Was bald schließt, nach hinten (stabil, sonst bleibt die Mischung).
  final soon = out.where((s) => (openMinutesLeft(s, now) ?? 0) < 120).toList();
  return [...out.where((s) => !soon.contains(s)), ...soon].take(max).toList();
}
