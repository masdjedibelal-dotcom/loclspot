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

/// Top Spots bei wenig Leben: aus jeder Kategorie die 1–2 besten
/// (destinationScore), nur was noch mindestens eine Stunde offen hat.
/// Kategorien, die zur Tageszeit passen, bekommen 2 Plätze und stehen vorne,
/// die anderen einen; danach füllen weitere offene Orte auf. Was bald
/// schließt (unter 2 Std.), rutscht nach hinten.
List<LoclSpot> quietTopSpots(Iterable<LoclSpot> pool, DateTime now, {int max = 10, Set<String> skip = const {}, Weather? weather}) {
  final slot = daySlot(now);
  // Tageszeit und Wetter zusammen (Belal 14.12.: nicht nur Zeit, auch Wetter).
  double fit(LoclSpot s) => slotWeight(s, slot) + weatherWeight(s, weather);
  double score(LoclSpot s) {
    final left = openMinutesLeft(s, now) ?? 0;
    return destinationScore(s) + fit(s) * 2 - (left < 120 ? 3 : 0);
  }

  final byKind = <String, List<LoclSpot>>{};
  for (final s in pool) {
    if (skip.contains(s.id) || !s.hasName || s.isJunk || s.isVenue || s.needsLife) continue;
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
  final take = {for (final k in kinds) k: fit(byKind[k]!.first) >= 1.5 ? 2 : 1};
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
  final t = '${l.title} ${l.description ?? ''}'.toLowerCase();
  bool has(String p) => RegExp(p).hasMatch(t);
  final slot = daySlot(now);
  final m = now.month, wd = now.weekday;
  final weekend = wd >= DateTime.friday;
  var f = 0.0;
  // Jahreszeit
  final summer = m >= 5 && m <= 9;
  final winter = m == 12 || m <= 2 || m == 11;
  if (has(r'biergärten|seen |seen$|sommer|baden|isar\b')) f += summer ? 2 : -5;
  if (has(r'winter|märkte|glühwein')) f += (m == 12 || (m == 1 && now.day <= 6)) ? 3 : -5;
  if (has(r'januar|neu anfangen')) f += m == 1 ? 3 : -5;
  if (has(r'regentag|drinnen')) f += weather == null ? (winter ? 0.5 : -0.5) : (weather.inside ? 3.5 : -2);
  // Wetter: bei Regen/Kälte nichts draußen, bei Sonne raus.
  final outdoorList = has(r'biergärten|seen |seen$|sommer|baden|isar\b|rooftop|aussicht|laufstrecke');
  if (weather != null && outdoorList) f += weather.rain ? -4 : weather.cold ? -1.5 : weather.nice ? 1.5 : 0;
  if (weather != null && weather.inside && has(r'sauna|bouldern|spieleabend|quiz|kaffee|kino|museum')) f += 1;
  if (has(r'laufstrecke')) f += slot == DaySlot.morning || slot == DaySlot.afternoon ? 0.5 : -3;
  // Tageszeit
  if (has(r'brunch|frühstück')) f += slot == DaySlot.morning || (slot == DaySlot.noon && wd >= DateTime.saturday) ? 3 : -3;
  if (has(r'kaffee')) f += slot == DaySlot.morning || slot == DaySlot.afternoon ? 2 : (slot == DaySlot.noon ? 0.5 : -3);
  if (has(r'\bbars?\b|weinbar|rooftop|drinks|kneipe')) f += slot == DaySlot.evening || slot == DaySlot.late ? 3 : (slot == DaySlot.afternoon ? -0.5 : -3);
  if (has(r'quiz|spieleabend')) f += slot == DaySlot.evening ? 2.5 : (slot == DaySlot.late ? 1 : -2);
  if (has(r'essen|pizza|pasta|ramen|vegetarisch|vegan|teilen')) f += slot == DaySlot.noon || slot == DaySlot.evening ? 2 : (slot == DaySlot.late ? 0 : -1);
  if (has(r'date')) f += slot == DaySlot.evening ? 1.5 : 0;
  if (has(r'bouldern|sport')) f += slot == DaySlot.afternoon || slot == DaySlot.evening ? 1 : (slot == DaySlot.late ? -3 : 0);
  if (has(r'geburtstag')) f += slot == DaySlot.evening ? 0 : -1.5;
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
