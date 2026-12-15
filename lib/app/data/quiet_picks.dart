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

/// Wie gut eine dale-Liste gerade passt (Tageszeit, Wochentag, Jahreszeit,
/// Viertel). Unter 0 passt sie gerade nicht. Erkennung über den Titel, weil
/// die dale-Listen keine Tags haben.
double listFit(LoclList l, DateTime now, {String? district, Weather? weather}) {
  // Nur der Titel: Beschreibungen nennen oft das Gegenteil ("mitten im Winter").
  final t = l.title.toLowerCase();
  bool has(String p) => RegExp(p).hasMatch(t);
  final slot = daySlot(now);
  final morning = slot == DaySlot.morning, noon = slot == DaySlot.noon, afternoon = slot == DaySlot.afternoon;
  final evening = slot == DaySlot.evening, late = slot == DaySlot.late, day = morning || noon || afternoon;
  final m = now.month, wd = now.weekday;
  final weekend = wd >= DateTime.friday;
  final workday = wd <= DateTime.friday;
  // Wetter (Abgleich mit dem Listen-Doc, 15.12.): sonnig, Regen, kalt/grau.
  final w = weather;
  final sunny = w != null && w.sunny;
  final rain = w != null && w.rain;
  final grey = w != null && !w.sunny && !w.rain;
  final coldOrGrey = w != null && (w.cold || grey);
  var f = 0.0;

  // Jahreszeit
  final summer = m >= 5 && m <= 9;
  final winter = m == 12 || m <= 2 || m == 11;
  final warmOnly = has(r'biergärten|seen |seen$|sommer|baden|isar\b');
  if (warmOnly) f += summer ? 2 : -5;
  if (has(r'winter|märkte|glühwein')) f += (m == 12 || (m == 1 && now.day <= 6)) ? 3 : -5;
  if (has(r'januar|neu anfangen')) f += m == 1 ? 3 : -5;

  // Wetter
  if (has(r'regentag|drinnen')) f += w == null ? (winter ? 0.5 : -0.5) : (w.inside || grey ? 3.5 : -2);
  if (has(r'sonne tanken')) f += !day ? -5 : w == null ? 0 : sunny ? 4 : -3;
  // Sonne, auch kalt: Laufen, Aussicht, Wochenende draußen.
  final sunAnyTemp = has(r'rooftop|aussicht|laufstrecke|erstes wochenende');
  if (w != null && warmOnly) f += rain ? -4 : w.nice ? 1.5 : w.cold ? -2 : 0;
  if (w != null && sunAnyTemp) f += rain ? -4 : sunny ? 1.5 : -0.5;
  if (rain && has(r'spieleabend|quiz|bouldern|kuchen|wirtshaus|kultur|verzaubern|kino|museum|sauna')) f += 1.5;
  if (coldOrGrey && has(r'winter|weinbar|teilen|pho|kneipe|wirtshaus|kuchen')) f += 1;
  if (w != null && w.nice && has(r'pho|kneipe|wirtshaus|kuchen')) f -= 1.5;

  // Tageszeit
  if (has(r'vor der arbeit')) {
    f += morning && workday ? 3.5 : -4;
  } else if (has(r'brunch|frühstück')) {
    f += morning || (noon && wd >= DateTime.saturday) ? 3 : -3;
  }
  if (has(r'kuchen')) {
    f += afternoon ? 3 : (noon ? 0.5 : -3);
  } else if (has(r'kaffee')) {
    f += morning || afternoon ? 2 : (noon ? 0.5 : -3);
  }
  if (has(r'döner|auf die hand')) {
    f += noon ? 2.5 : late ? 3 : evening ? 0.5 : -2;
  } else if (has(r'tapas|kleine teller')) {
    f += evening ? 2.5 : late ? 0.5 : -2;
  } else if (has(r'pho|ramen')) {
    f += noon || evening ? 2 : late ? 0.5 : -1.5;
  } else if (has(r'essen|pizza|pasta|vegetarisch|vegan|teilen|dinner')) {
    f += noon || evening ? 2 : (late ? 0 : -1);
  }
  if (has(r'kneipe')) {
    f += evening || late ? 3 : -3;
  } else if (has(r'\bbars?\b|weinbar|rooftop|drinks')) {
    f += evening || late ? 3 : (afternoon ? -0.5 : -3);
  }
  if (has(r'wirtshaus')) f += noon || evening ? 2 : -1;
  if (has(r'kultur|verzaubern')) f += afternoon || evening ? 1.5 : -1;
  if (has(r'quiz|spieleabend')) f += evening ? 2.5 : (late ? 1 : -2);
  if (has(r'date')) f += evening ? 1.5 : 0;
  if (has(r'bouldern|sport')) f += afternoon || evening ? 1 : (late ? -3 : 0);
  if (has(r'laufstrecke')) f += morning || afternoon ? 0.5 : -3;
  if (has(r'geburtstag')) f += evening ? 0 : -1.5;

  // Wochentag
  if (has(r'wochenende')) f += weekend ? 1.5 : -1.5;
  if (has(r'sonntag')) f += wd == DateTime.sunday || wd == DateTime.saturday ? 2 : -3;
  // Immer gut (kleiner Grundwert)
  if (has(r'allein|kennenlernen|gehypt|ohne druck')) f += 0.8;
  // Viertel-Listen nur im passenden Viertel vorne.
  const quarters = ['giesing', 'glockenbach', 'isarvorstadt', 'haidhausen', 'maxvorstadt', 'schwabing', 'sendling', 'westend'];
  final q = quarters.where(t.contains).toList();
  if (q.isNotEmpty && !has(r'sonntag')) {
    final d = (district ?? '').toLowerCase();
    f += q.any(d.contains) ? 2.5 : -1;
  }
  return f;
}

/// 2–3 dale-Listen, die gerade passen. Mindestens eine ist immer da
/// (dann die beste, auch wenn nichts richtig passt). Bei Gleichstand
/// wechselt die Reihenfolge stündlich, damit Home nicht immer gleich ist.
List<LoclList> quietLists(List<LoclList> lists, DateTime now, {String? district, int max = 3, Weather? weather}) {
  if (lists.isEmpty) return const [];
  final scored = [
    for (var i = 0; i < lists.length; i++) (lists[i], listFit(lists[i], now, district: district, weather: weather) + ((i + now.hour) % lists.length) * 0.01),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  final good = [for (final x in scored) if (x.$2 > 0.5) x.$1];
  if (good.isEmpty) return [scored.first.$1];
  return good.take(max).toList();
}

/// Eine fertige Idee für "Aktivität starten" (statt "Noch keine Aktivität").
class ActivityIdea {
  const ActivityIdea({required this.title, required this.spot, this.event, this.activity});
  final String title;
  final LoclSpot spot;
  final LoclEvent? event;

  /// Vorbelegte Art aus meetupActivities (null = wählt der Nutzer).
  final String? activity;
}

/// Kurzer Satz zu einem Ort: "Auf einen Drink", "Bouldern gehen" …
String ideaPhrase(LoclSpot s) {
  final t = s.info?.type ?? '';
  final n = '${s.info?.typeLabel ?? ''} ${s.name}'.toLowerCase();
  if (t == 'climbing_gym' || n.contains('boulder') || n.contains('kletter')) return 'Bouldern gehen';
  if (t == 'bowling_alley') return 'Bowling spielen';
  if (t == 'escape_room') return 'Escape Room spielen';
  if (t == 'karaoke') return 'Karaoke singen';
  if (t == 'ice_skating_rink') return 'Eislaufen gehen';
  if (t == 'swimming_pool' || t == 'public_bath') return 'Schwimmen gehen';
  if (t == 'sauna' || t == 'spa') return 'In die Sauna';
  if (t == 'movie_theater') return 'Zusammen ins Kino';
  if (t == 'comedy_club' || n.contains('comedy')) return 'Zur Comedy';
  if (t == 'live_music_venue' || t == 'jazz_club' || t == 'concert_hall') return 'Live-Musik hören';
  if (_isStage(s)) return 'Zusammen ins Theater';
  if (t == 'wine_bar') return 'Auf ein Glas Wein';
  if (t == 'beer_garden') return 'In den Biergarten';
  if (t == 'brunch_restaurant' || t == 'breakfast_restaurant') return 'Zusammen frühstücken';
  return switch (quietKind(s)) {
    'cafe' => 'Auf einen Kaffee',
    'bar' => s.category == 'nightlife' ? 'Tanzen gehen' : 'Auf einen Drink',
    'culture' => 'Ausstellung anschauen',
    'outdoor' => 'Raus an die Luft',
    'sport' => 'Zusammen aktiv sein',
    'food' => 'Zusammen essen',
    _ => 'Zusammen hingehen',
  };
}

/// 3 Ideen aus offenen Top Spots und Events von heute (höchstens ein Event,
/// damit es nicht "Heute los" wiederholt), jede Art nur einmal.
List<ActivityIdea> activityIdeas(List<LoclSpot> openSpots, List<(LoclEvent, LoclSpot)> eventsToday, {int max = 3, String? Function(LoclSpot)? activityOf}) {
  final out = <ActivityIdea>[];
  final phrases = <String>{};
  if (eventsToday.isNotEmpty) {
    final (e, sp) = eventsToday.first;
    out.add(ActivityIdea(title: 'Zusammen zu ${e.title}', spot: sp, event: e));
  }
  for (final s in openSpots) {
    if (out.length >= max) break;
    if (out.any((i) => i.spot.id == s.id)) continue;
    final p = ideaPhrase(s);
    if (!phrases.add(p)) continue;
    out.add(ActivityIdea(title: '$p · ${s.name}', spot: s, activity: activityOf?.call(s)));
  }
  return out;
}
