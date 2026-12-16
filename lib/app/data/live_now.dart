import '../widgets/spot_map.dart';
import 'locl_store.dart';
import 'interests.dart';
import 'models.dart';
import 'scoring.dart';
import 'start_areas.dart';

/// "6 Min. zu Fuß" (bis 2 km), sonst "3,4 km".
String walkText(double? km) => reachText(km);

/// Umkreis des Jetzt-Feeds: ca. 20 Minuten zu Fuß.
const feedRadiusKm = 1.6;

/// Erreichbarkeit statt Kilometer (Belal 13.12.): Luftlinie in km.
const reachOptions = <(double, String, String)>[
  (0.8, '10 Min. zu Fuß', 'walk'),
  (1.6, '20 Min. zu Fuß', 'walk'),
  (12.0, '30 Min. mit dem Auto', 'car'),
  (25.0, '1 Std. mit dem Auto', 'car'),
];
/// Top Spots (Belal 13.12./14.12.): je Kategorie sinnvolle Wege, auch mit
/// dem Rad. Kaffee/Bars/Essen: zu Fuß oder kurz mit dem Rad; Parks, Sport,
/// Kultur, Clubs: zu Fuß, Rad oder Auto. Jede weitere Stufe zeigt nur Orte
/// jenseits der vorigen (andere Ergebnisse).
List<(double, String, String)> topReach(String category) => switch (category) {
      'cafe' || 'bar' || 'food' => const [(0.8, '10 Min. zu Fuß', 'walk'), (1.6, '20 Min. zu Fuß', 'walk'), (3.75, '15 Min. mit dem Rad', 'bike')],
      'outdoor' => const [(1.6, '20 Min. zu Fuß', 'walk'), (5.0, '20 Min. mit dem Rad', 'bike'), (25.0, '1 Std. mit dem Auto', 'car')],
      _ => const [(1.6, '20 Min. zu Fuß', 'walk'), (3.75, '15 Min. mit dem Rad', 'bike'), (12.0, '30 Min. mit dem Auto', 'car')],
    };

/// Untergrenze zur gewählten Stufe: die vorige Stufe (0 für die erste).
double topMinKm(String category, double km) {
  double prev = 0;
  for (final o in topReach(category)) {
    if (o.$1 >= km) return prev;
    prev = o.$1;
  }
  return prev;
}

/// Weg in Minuten passend zum gewählten Filter (Belal 14.12.: bei "Auto"
/// nicht "mit dem Rad" anzeigen).
String reachTextFor(double? km, String mode) {
  if (km == null) return '';
  switch (mode) {
    case 'bike':
      return '${(km * 4).ceil().clamp(1, 600)} Min. mit dem Rad';
    case 'car':
      final car = (km * 2 + 5).ceil();
      return car >= 90 ? '${(car / 60).round()} Std. mit dem Auto' : '$car Min. mit dem Auto';
    default:
      return reachText(km);
  }
}

/// Fortbewegung der Stufe, die zu [km] gehört.
String reachMode(List<(double, String, String)> options, double km) =>
    options.where((o) => o.$1 == km).firstOrNull?.$3 ?? (km > 2 ? 'car' : 'walk');

/// Zeit-Auswahl der Events-Seite (Belal 15.12.: als Menü wie überall).
const eventWhenFilters = ['Jederzeit', 'Heute', 'Morgen', 'Wochenende', 'Diese Woche', 'Diesen Monat'];
bool eventInRange(LoclEvent e, String range, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final running = e.isLive(now) || (e.isMultiDay && e.runsOn(now));
  if (!(running || e.start.isAfter(now))) return false;
  final d = running ? 0 : DateTime(e.start.year, e.start.month, e.start.day).difference(today).inDays;
  return switch (range) {
    'Heute' => d <= 0,
    // Mehrtägige zählen, wenn sie morgen noch laufen ("Täglich bis …").
    'Morgen' => d == 1 || (e.isMultiDay && e.runsOn(today.add(const Duration(days: 1)))),
    'Wochenende' => (running && now.weekday >= DateTime.friday) || (e.start.weekday >= DateTime.friday && d <= 6) || (e.isMultiDay && d <= 6),
    'Diese Woche' => d <= 7,
    'Diesen Monat' => d <= 31,
    'Dieses Jahr' => e.start.year == now.year || d <= 365,
    _ => true,
  };
}

String reachLabel(double km) {
  for (final r in reachOptions) {
    if (km <= r.$1) return r.$2;
  }
  return reachOptions.last.$2;
}

String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Roter Faden: alles hängt am Spot. Sammelt pro Spot, was gerade dort los
/// ist: Freunde vor Ort (letzte 2 Stunden), Andrang, Bild des letzten
/// Moments und Uhrzeit des nächsten Events oder Treffens.
class LiveNow {
  /// Performance (Belal 14.12.): einmal pro Datenstand rechnen, nicht bei
  /// jedem Neuzeichnen.
  static LiveNow? _last;
  static int _lastVersion = -1;
  static LiveNow of(LoclStore store) {
    final l = _last;
    if (l != null && identical(l.store, store) && _lastVersion == store.version) return l;
    _lastVersion = store.version;
    return _last = LiveNow(store);
  }

  LiveNow(this.store) {
    final now = store.now;
    final bySpot = store.momentsBySpot;
    for (final e in bySpot.entries) {
      final ms = [...e.value]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      photo[e.key] = ms.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl!).firstOrNull;
      latest[e.key] = ms.first;
      // Alle, die dort gepostet haben (Freunde zuerst): für Avatare auf Karten.
      final ppl = <String, LoclPerson>{};
      for (final m in ms) {
        if (m.author.id != store.userId) ppl.putIfAbsent(m.author.id, () => m.author);
      }
      people[e.key] = [
        ...ppl.values.where((p) => store.following.contains(p.id)),
        ...ppl.values.where((p) => !store.following.contains(p.id)),
      ];
      final seen = <String>{};
      for (final m in ms) {
        if (store.following.contains(m.author.id) && now.difference(m.createdAt).inMinutes < 120 && seen.add(m.author.id)) {
          (friends[e.key] ??= []).add(m.author);
        }
      }
    }
    // Eingecheckte (ohne Moment) hinten anhängen, Freunde zuerst.
    for (final e in store.liveFaces.entries) {
      final list = people[e.key] ??= [];
      final add = [for (final p in e.value) if (p.id != store.userId && !list.any((x) => x.id == p.id)) p]
        ..sort((a, b) => (store.following.contains(b.id) ? 1 : 0) - (store.following.contains(a.id) ? 1 : 0));
      list.addAll(add);
      for (final p in add) {
        if (store.following.contains(p.id) && !(friends[e.key]?.any((f) => f.id == p.id) ?? false)) (friends[e.key] ??= []).add(p);
      }
    }
    // Pro Spot genau EIN Pin. Was dort geplant ist, wird gesammelt und nach
    // Wichtigkeit sortiert: laufendes Event > Event in den nächsten 12 h >
    // Gesuch. Das wichtigste steht im Badge, der Rest als "+N". Ein Event
    // übernimmt den Fokus (Titel statt Spot-Name).
    final plans = <String, List<(int, DateTime, String, bool, String?)>>{};
    for (final m in store.feedMeetups) {
      final sid = m.spotId;
      if (sid == null) continue; // Gesuche ohne Ort stehen nur im Feed.
      final t = m.startsAt;
      if (t != null && t.isBefore(now.subtract(const Duration(hours: 3)))) continue; // abgelaufen
      final label = t == null
          ? m.activity ?? 'Aktivität'
          : t.isAfter(now)
              ? '${hm(t)} · ${m.activity ?? 'Aktivität'}'
              : (m.activity ?? 'Aktivität');
      (plans[sid] ??= []).add((1, t ?? now.add(const Duration(days: 30)), label, true, null));
      for (final p in [m.host, ...m.joiners]) {
        if (store.following.contains(p.id) && !(friends[sid] ?? const []).any((x) => x.id == p.id)) {
          (friends[sid] ??= []).add(p);
        }
      }
    }
    for (final e in store.events) {
      if (e.isLive(now)) {
        (plans[e.spotId] ??= []).add((3, e.start, '★ LIVE', false, e.title));
      } else if (e.isMultiDay && e.runsOn(now)) {
        // Markt/Fest läuft über mehrere Tage: jeden Tag auf der Karte.
        (plans[e.spotId] ??= []).add((2, now, '★ ${e.title}', false, e.title));
      } else if (!e.timeUnknown && e.start.isAfter(now) && e.start.difference(now).inHours < 12) {
        (plans[e.spotId] ??= []).add((2, e.start, '★ ${hm(e.start)}', false, e.title));
      }
    }
    for (final entry in plans.entries) {
      final list = entry.value..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : a.$2.compareTo(b.$2));
      final top = list.first;
      badge[entry.key] = list.length > 1 ? '${top.$3} +${list.length - 1}' : top.$3;
      badgeLive[entry.key] = top.$4;
      if (top.$5 != null) focus[entry.key] = top.$5!;
      if (top.$1 >= 2) eventPrio[entry.key] = top.$1;
    }
  }

  final LoclStore store;

  // Flüssig-Paket 2 (Belal 15.12.): Events und Aktivitäten je Ort einmal
  // sortieren. Vorher lief jede Frage ("Event heute?", "Aktivitäten hier?")
  // für jeden Ort über alle Events, beim Sortieren der Karte tausendfach.
  late final Map<String, List<LoclEvent>> _eventsAt = () {
    final m = <String, List<LoclEvent>>{};
    for (final e in store.events) {
      (m[e.spotId] ??= []).add(e);
    }
    return m;
  }();
  late final Map<String, List<LoclMeetup>> _meetupsAt = () {
    final m = <String, List<LoclMeetup>>{};
    for (final x in store.feedMeetups) {
      final sid = x.spotId;
      if (sid != null) (m[sid] ??= []).add(x);
    }
    return m;
  }();
  List<LoclEvent> _events(String spotId) => _eventsAt[spotId] ?? const [];
  List<LoclMeetup> _meetups(String spotId) => _meetupsAt[spotId] ?? const [];
  final Map<String, double> _rankMemo = {};

  final Map<String, List<LoclPerson>> friends = {};

  /// Wer dort gerade Momente hat (Freunde zuerst), ohne mich.
  final Map<String, List<LoclPerson>> people = {};
  final Map<String, String?> photo = {};
  final Map<String, LoclMoment> latest = {};
  final Map<String, String> badge = {};
  final Map<String, bool> badgeLive = {};

  /// Event-Titel, der den Spot-Namen auf dem Pin ersetzt (Event im Fokus).
  final Map<String, String> focus = {};
  final Map<String, int> eventPrio = {};

  /// Personen gerade dort (letzte 2 Stunden): Check-ins oder Momente, jede
  /// Person einmal. Ältere Momente zählen hier nicht ("heute gepostet").
  /// Kommen gerade Leute dazu? Mind. 2 neue Momente in 30 Min. oder
  /// mind. 2 Check-ins mehr als vor 10–45 Min. (Belal 13.12.: "Wird voll ↑" nur ehrlich).
  bool growing(String spotId) {
    final now = store.now;
    final fresh = <String>{
      for (final m in store.momentsBySpot[spotId] ?? const <LoclMoment>[])
        if (now.difference(m.createdAt).inMinutes < 30) m.author.id,
    };
    if (fresh.length >= 2) return true;
    final before = store.liveBefore(spotId);
    return before != null && store.realLive(spotId) - before >= 2;
  }

  /// Wird gerade beliebter (Belal 15.12. abends: "lebende Effekte gerne mit
  /// Orten, die steigen"). Nur echte Leute: mind. 2 da und entweder
  /// [growing] oder in den letzten 30 Min. mind. 2 Check-ins und doppelt so
  /// viele wie im Schnitt der 90 Min. davor (Server, ohne dale-Team).
  bool trending(String spotId) {
    if (present(spotId) < 2) return false;
    if (growing(spotId)) return true;
    final t = store.liveTrend[spotId];
    if (t == null) return false;
    final (recent, earlier) = t;
    return recent >= 2 && recent * 3 > earlier * 2;
  }

  int present(String spotId) {
    final now = store.now;
    final recent = <String>{
      for (final m in store.momentsBySpot[spotId] ?? const <LoclMoment>[])
        if (now.difference(m.createdAt).inMinutes < 120 && !m.author.isDemo) m.author.id,
    };
    // Ohne dale-Team (Belal 15.12.): die Zahl zeigt nur echte Leute.
    final checkins = store.realLive(spotId);
    // Check-ins kennen wir nur als Zahl: die größere Zahl ist die ehrliche Untergrenze.
    return checkins > recent.length ? checkins : recent.length;
  }

  /// Momente der letzten 24 Stunden.
  int momentsToday(String spotId) => store.momentsBySpot[spotId]?.length ?? 0;

  /// Anzeige-Zahl für Pins und Karten: Personen gerade da.
  int count(String spotId) => present(spotId);

  /// Eine Grund-Zeile pro Spot, immer in derselben Reihenfolge:
  /// Freunde > Event > Aktivität > Leute da > Momente heute > Gespeichert > Weg.
  String reason(LoclSpot s) {
    final fr = friends[s.id] ?? const <LoclPerson>[];
    if (fr.isNotEmpty) {
      final names = fr.map((p) => p.firstName).toList();
      return switch (names.length) {
        1 => '${names[0]} ist da',
        2 => '${names[0]} und ${names[1]} sind da',
        _ => '${names[0]}, ${names[1]} und ${names.length - 2} weitere sind da',
      };
    }
    final now = store.now;
    for (final e in _events(s.id)) {
      if (e.isLive(now)) return 'Event läuft gerade';
      if (e.isMultiDay && e.runsOn(now)) return '${e.title} · ${e.untilText}';
      if (!e.timeUnknown && e.start.isAfter(now) && e.start.difference(now).inHours < 12) return 'Event um ${hm(e.start)}';
    }
    final ms = _meetups(s.id);
    if (ms.isNotEmpty) {
      final m = ms.first;
      final t = m.startsAt;
      final n = m.joiners.length;
      return '${t != null && t.isAfter(now) ? 'Aktivität um ${hm(t)}' : 'Aktivität'}${n > 0 ? ' · $n dabei' : ''}';
    }
    final p = present(s.id);
    if (p > 0) return p == 1 ? '1 Person gerade da' : '$p Leute gerade da';
    final today = momentsToday(s.id);
    if (today > 0) return today == 1 ? '1 Moment heute' : '$today Momente heute';
    if (store.isSaved(s.id)) return 'Gespeichert';
    return walkText(s.distanceKm);
  }

  /// Hat der Spot gerade einen echten Grund (mehr als nur Nähe)?
  bool hasReason(LoclSpot s) =>
      (friends[s.id]?.isNotEmpty ?? false) ||
      badge.containsKey(s.id) ||
      present(s.id) > 0 ||
      momentsToday(s.id) > 0;

  /// EINE Regel für Feed und Karte: Spot hat gerade einen Grund. Orte wie
  /// Kino/Theater nur, wenn dort ein Event oder eine Aktivität ist.
  bool showsUp(LoclSpot s) => hasReason(s) && (!s.isVenue || badge.containsKey(s.id));

  /// Ranking für ein Event, auf derselben Skala wie Spots und Aktivitäten,
  /// damit sich beides sauber mischen lässt.
  double rankEvent(LoclEvent e) {
    final now = store.now;
    final s = store.spot(e.spotId);
    final soon = e.isLive(now) ? 0 : e.start.difference(now).inMinutes.abs();
    return Ranking.score(
      friends: e.groupId != null && store.isMember(e.groupId!) ? 1 : 0,
      busy: e.going ~/ 3 + e.interested ~/ 5,
      km: s?.distanceKm,
      freshMinutes: soon,
      personal: s == null || !store.taste.isEmpty ? 0 : store.interestScore(spotInterests(s)),
      // Belal 16.12.: oft gespeichert / empfohlen zählt mit.
      fit: store.taste.fitEvent(e, s) * TasteWeights.events + store.socialScore('event', e.id),
    );
  }

  /// Offene Aktivitäten am Spot (nicht voll, nicht vorbei).
  int openActs(String spotId) {
    final now = store.now;
    final ms = _meetups(spotId);
    if (ms.isEmpty) return 0;
    final from = now.subtract(const Duration(hours: 1));
    return ms.where((m) => !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(from))).length;
  }

  /// Läuft heute ein Event am Spot (oder in den nächsten 12 Stunden)?
  bool eventToday(String spotId) {
    final now = store.now;
    return _events(spotId).any((e) => e.isLive(now) || (e.isMultiDay && e.runsOn(now)) || (e.start.isAfter(now) && e.start.difference(now).inHours < 12));
  }

  /// EIN Ranking für Feed, Karte, Storys (Umbau 13.12., Belal):
  /// Freunde dort > offene Aktivitäten > Event heute > Leute dort (Menge)
  /// > Qualität; Entfernung zieht ab.
  double rank(LoclSpot s) => _rankMemo[s.id] ??= _rank(s);

  double _rank(LoclSpot s) {
    final now = store.now;
    final last = latest[s.id];
    final freshMin = last == null ? null : now.difference(last.createdAt).inMinutes;
    final unseen = (store.momentsBySpot[s.id] ?? const <LoclMoment>[]).where((m) => !store.isSeen(m.id)).length;
    return Ranking.score(
      friends: friends[s.id]?.length ?? 0,
      acts: openActs(s.id),
      event: eventToday(s.id),
      busy: present(s.id) * 2 + momentsToday(s.id),
      km: s.distanceKm,
      freshMinutes: freshMin,
      personal: (store.isSaved(s.id) ? 1 : 0) + (store.taste.isEmpty && store.interestScore(spotInterests(s)) > 0 ? 2 : 0),
      // Personalisierung (16.12.): "Passt zu dir" etwa so stark wie Qualität.
      // Bekannte Orte (war ich schon) als Empfehlung etwas weniger.
      fit: store.taste.fitSpot(s) * TasteWeights.home * (store.taste.knows(s) ? 0.6 : 1) + store.socialScore('spot', s.id),
      unseen: unseen > 0,
      base: store.daleScore(s),
      quality: quality(s),
    );
  }

  /// Qualität 0–10 aus Google-Bewertung (nur intern, nie angezeigt):
  /// Bayes-Mittel, damit 5,0 bei 3 Stimmen nicht vor 4,6 bei 2.000 landet,
  /// plus etwas Bekanntheit (viele Stimmen).
  /// Qualität + "kann man hier was machen" zur Uhrzeit (Belal 13.12.).
  double quality(LoclSpot s) => spotQuality(s) + s.doFit(store.now.hour) * 0.8;

  /// Ranking für Aktivitäten (Umbau 13.12.): Freunde dabei > eigene Gruppe
  /// > startet bald (bis 3 h, "Jetzt" vorne) > knapp (wenige Plätze frei)
  /// > passt zu Interessen > neu; Entfernung zieht ab.
  double rankMeetup(LoclMeetup m) {
    final now = store.now;
    final friendsIn = [m.host, ...m.joiners].where((p) => store.following.contains(p.id)).length;
    final start = m.startsAt;
    final mins = start == null ? 0 : start.difference(now).inMinutes;
    final soon = start == null ? 1.0 : (mins <= 0 ? 1.0 : mins <= 180 ? 1 - mins / 180 * 0.6 : 0.0);
    final inGroup = m.groupId != null && store.myGroups.any((g) => g.id == m.groupId);
    final left = m.spotsLeft;
    final scarce = left != null && left > 0 && left <= 2;
    final d = (store.meetupDistance(m) ?? 3).clamp(0, 30).toDouble();
    return friendsIn.clamp(0, 3) * 40.0 +
        (inGroup ? 24 : 0) +
        soon * 12 +
        (scarce ? 6 : 0) +
        (store.taste.isEmpty
            ? store.interestScore(meetupInterests(m)).clamp(0, 3) * 3.0
            : store.taste.fitMeetup(m, m.spotId == null ? null : store.spot(m.spotId!)) * TasteWeights.meetups) +
        m.joiners.length.clamp(0, 6) * 0.8 -
        d * 1.2;
  }

  /// "Dein Wochenende": Donnerstag bis Sonntag bis zu 5 Aktivitäten und
  /// Events von Freitag bis Sonntag, nach Interessen, Gruppen, Freunden und
  /// Start-Vierteln sortiert. Außerhalb dieser Tage leer.
  List<Object> weekend() {
    final now = store.now;
    if (now.weekday < DateTime.thursday) return const [];
    final today = DateTime(now.year, now.month, now.day);
    final fri = now.weekday <= DateTime.friday ? today.add(Duration(days: DateTime.friday - now.weekday)) : today;
    final end = today.add(Duration(days: 8 - now.weekday)); // Montag 0 Uhr
    bool inWindow(DateTime t) => !t.isBefore(fri) && t.isBefore(end) && t.isAfter(now);
    double area(double? la, double? ln) => startAreaAt(la, ln) != null ? 1 : 0;
    final scored = <(Object, double)>[];
    for (final m in store.feedMeetups) {
      final t = m.startsAt;
      if (t == null || !inWindow(t) || m.host.id == store.userId) continue;
      final s = m.spotId == null ? null : store.spot(m.spotId!);
      scored.add((m, rankMeetup(m) + area(s?.lat ?? m.areaLat, s?.lng ?? m.areaLng)));
    }
    for (final e in store.events) {
      if (!inWindow(e.start)) continue;
      final s = store.spot(e.spotId);
      scored.add((e, rankEvent(e) + area(s?.lat, s?.lng)));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final x in scored.take(5)) x.$1];
  }

  /// Einmal pro Datenstand (vorher bei jedem Aufbau der Karte neu, zweimal je Bild).
  late final Map<String, SpotPinData> pins = {
        for (final s in store.located)
          s.id: SpotPinData(
            // Ruhige Spots bleiben kleine Punkte, damit die Karte nicht zu voll wird.
            image: photo[s.id] ?? store.coverFor(s),
            moment: photo[s.id] != null,
            friends: friends[s.id] ?? const [],
            people: people[s.id] ?? const [],
            count: count(s.id),
            badge: badge[s.id],
            badgeLive: badgeLive[s.id] ?? false,
            title: focus[s.id],
            live: showsUp(s),
            acts: openActs(s.id),
            trending: trending(s.id),
            moments: momentsToday(s.id),
            joins: _meetups(s.id).fold(0, (n, m) => n + m.joiners.length),
            // Belal 14.12.: "Beliebt" nur als kleine Pille, nie an einer Foto-Kachel.
            // Personalisierung (16.12.): "Will ich hin" steht am Pin und bekommt
            // auch ohne Leben eine Kachel.
            line: pinLine(s) ?? (_want(s) ? 'Will ich hin' : _tip(s) && photo[s.id] == null ? 'Beliebt' : null),
            tip: !showsUp(s) && (_tip(s) || _want(s)),
          ),
      };

  /// Richtig gute Orte (viele Bewertungen, hohe Bewertung): auch ohne
  /// Aktivität eine Kachel auf der Karte. Sterne werden nie gezeigt.
  bool _want(LoclSpot s) => !store.taste.off && store.taste.want.contains(s.id);

  bool _tip(LoclSpot s) => s.isTop || ((s.info?.ratingCount ?? 0) >= 300 && (s.info?.rating ?? 0) >= 4.5 && !s.isVenue);

  /// Kurze Zeile am Pin (Umbau 13.12.): Aktivität bald > Event heute >
  /// Andrang. Nur Echtes, sonst nichts.
  String? pinLine(LoclSpot s) {
    // Freunde stehen als Figur mit Namen neben dem Pin (Entwurf), nicht als Text.
    final now = store.now;
    final soon = [
      for (final m in _meetups(s.id))
        if (!m.isFull && m.startsAt != null && m.startsAt!.difference(now).inMinutes.abs() <= 180) m
    ]..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
    if (soon.isNotEmpty) {
      final m = soon.first;
      final mins = m.startsAt!.difference(now).inMinutes;
      final a = m.activity ?? 'Aktivität';
      return mins <= 0 ? '$a jetzt' : mins < 60 ? '$a in $mins Min.' : '$a ${hm(m.startsAt!)}';
    }
    for (final e in _events(s.id)) {
      if (e.isLive(now) || (e.isMultiDay && e.runsOn(now))) return '★ ${e.title}';
      if (!e.timeUnknown && e.start.isAfter(now) && e.start.difference(now).inHours < 12) {
        final t = e.title.length > 14 ? '${e.title.substring(0, 13)}…' : e.title;
        return '★ $t ${hm(e.start)}';
      }
    }
    final p = present(s.id);
    if (p >= 12) return 'Richtig voll';
    if (p >= 6 && growing(s.id)) return 'Wird voll';
    return null;
  }
}

/// Gemeinsame Wertung. Die Gewichte sind so gewählt, dass die Reihenfolge der
/// Faktoren klar bleibt: ein Freund schlägt viel Andrang, Andrang schlägt Nähe.
class Ranking {
  static double score({
    int friends = 0,
    int acts = 0,
    bool event = false,
    int busy = 0,
    double? km,
    int? freshMinutes,
    int personal = 0,
    bool unseen = false,
    double base = 0,
    double quality = 0,
    double fit = 0,
  }) {
    // Entfernung zählt wenig: alles in der gewählten Erreichbarkeit ist
    // "erreichbar", die Qualität entscheidet (Belal 13.12.).
    final d = (km ?? 5).clamp(0, 30).toDouble();
    final fresh = freshMinutes == null ? 0.0 : (1 - (freshMinutes.clamp(0, 240) / 240)) * 3;
    return friends * 40.0 + acts.clamp(0, 3) * 14.0 + (event ? 10.0 : 0) + (busy.clamp(0, 12)) * 4.0 + quality * 2.5 - d * 0.4 + fresh + personal * 1.5 + (unseen ? 2 : 0) + base * 0.3 + fit;
  }
}
