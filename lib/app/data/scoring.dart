import 'dart:math' as math;

import '../widgets/event_kinds.dart';
import 'interests.dart';
import 'models.dart';

/// Personalisierung (Belal 16.12.: "viel mehr individualisieren, Algorithmen
/// und Scoring einbauen"). Konzept: https://claude.ai/artifact/8LJTwWVh1f3o8KurtX8mxH
///
/// [Taste] ist das Geschmacksprofil einer Person. Es kommt vom Server
/// (RPC my_taste, aus Gespeichertem, Besuchen, Momenten, Zusagen,
/// Lieblingsspots, gespeicherten Listen, "Nicht mein Ding") und wird hier mit
/// dem ergänzt, was nur auf dem Handy liegt (Interessen, Orte angeschaut).
///
/// Die "Passt zu dir"-Werte liegen immer zwischen 0 und 10. Jeder Bereich der
/// App mischt sie mit eigenem Gewicht in sein Ranking (siehe [TasteWeights]).
/// Ohne Profil ist alles 0 und die App verhält sich wie vorher.
///
/// Reine Logik ohne Flutter-Widgets, damit es sich testen lässt.
class Taste {
  Taste({
    this.cats = const {},
    this.subs = const {},
    this.areas = const {},
    this.eventKinds = const {},
    this.want = const {},
    this.been = const {},
    this.dismissed = const {},
    this.hiddenEventKinds = const {},
    this.interests = const {},
    this.cuisines = const {},
    this.views = const {},
    this.signals = 0,
    this.off = false,
  });

  static final empty = Taste();

  /// Kategorie (cafe, food, …) → Summe der Signale.
  final Map<String, double> cats;

  /// Unterart ([tasteSub], z. B. "italienisch", "park", "museum") → Summe.
  final Map<String, double> subs;

  /// Viertel → Summe.
  final Map<String, double> areas;

  /// Event-Art ([EventKind.id]) → Summe.
  final Map<String, double> eventKinds;

  /// "Will ich hin", "War ich schon", "Nicht mein Ding" (Spot-IDs).
  final Set<String> want;
  final Set<String> been;
  final Set<String> dismissed;

  /// Abgewählte Event-Arten (Onboarding, user_settings.taste).
  final Set<String> hiddenEventKinds;
  final Set<String> interests;

  /// Gewählte Küchen (Onboarding), Schlüssel wie [tasteSub].
  final Set<String> cuisines;

  /// Orte angeschaut (nur lokal): Spot-ID → Anzahl Tage.
  final Map<String, int> views;

  /// Wie viele Orte schon Signale haben (ab ~5 trägt das Profil).
  final int signals;

  /// Personalisierung ausgeschaltet: alles neutral.
  final bool off;

  bool get isEmpty => off || (signals == 0 && interests.isEmpty && cuisines.isEmpty && want.isEmpty && views.isEmpty && eventKinds.isEmpty);

  /// Profil aus der Antwort von my_taste plus lokalem Wissen.
  factory Taste.fromJson(
    Map<String, dynamic>? j, {
    Set<String> interests = const {},
    Map<String, int> views = const {},
    Set<String> dismissed = const {},
    Set<String> hiddenEventKinds = const {},
    Set<String> cuisines = const {},
  }) {
    if (j?['off'] == true) return Taste(off: true);
    final cats = <String, double>{};
    final subs = <String, double>{};
    final areas = <String, double>{};
    void add(Map<String, double> m, String? k, double w) {
      if (k == null || k.isEmpty) return;
      m[k] = (m[k] ?? 0) + w;
    }

    var n = 0;
    for (final r in (j?['spots'] as List? ?? const [])) {
      if (r is! Map) continue;
      final w = (r['w'] as num?)?.toDouble() ?? 0;
      if (w == 0) continue;
      n++;
      add(cats, r['c'] as String?, w);
      add(subs, tasteSub(r['k'] as String?, r['l'] as String?), w);
      add(areas, r['d'] as String?, w);
    }
    final kinds = <String, double>{};
    for (final r in (j?['events'] as List? ?? const [])) {
      if (r is! Map) continue;
      final k = EventKind.ofTitle('${r['t'] ?? ''}', r['c'] as String?).id;
      add(kinds, k, (r['w'] as num?)?.toDouble() ?? 1);
    }
    Set<String> ids(String k) => {for (final x in (j?[k] as List? ?? const [])) '$x'};
    final t = j?['taste'] is Map ? Map<String, dynamic>.from(j!['taste'] as Map) : const <String, dynamic>{};
    List<String> strs(String k) => [for (final x in (t[k] as List? ?? const [])) '$x'];
    return Taste(
      cats: cats,
      subs: subs,
      areas: areas,
      eventKinds: kinds,
      want: ids('want'),
      been: ids('been'),
      dismissed: {...ids('dismissed'), ...dismissed},
      hiddenEventKinds: {...strs('hidden_event_kinds'), ...hiddenEventKinds},
      interests: {...interests, ...strs('interests')},
      cuisines: {...cuisines, for (final c in strs('cuisines')) tasteSub(null, c) ?? c},
      views: views,
      signals: n,
    );
  }

  /// Sättigung: viele Signale zählen nicht endlos. Negativ höchstens -1.
  static double sat(double? x) {
    if (x == null || x == 0) return 0;
    if (x < 0) return math.max(-1, x / 4);
    return 1 - math.exp(-x / 6);
  }

  /// Wie gut passt ein Ort zu dir? 0–10 (vor [dismissed] fragen, die fliegen raus).
  double fitSpot(LoclSpot s) {
    if (isEmpty) return 0;
    if (dismissed.contains(s.id)) return 0;
    final sub = tasteSub(s.info?.type, s.info?.typeLabel);
    var v = sat(cats[s.category]) * 2.5 + sat(sub == null ? null : subs[sub]) * 3.5 + sat(areas[s.info?.area]) * 0.8;
    if (spotInterests(s).intersection(interests).isNotEmpty) v += 1.5;
    if (sub != null && cuisines.contains(sub)) v += 2.5;
    if (want.contains(s.id)) v += 4;
    v += math.min(1.5, (views[s.id] ?? 0) * 0.5);
    return v.clamp(0.0, 10.0);
  }

  /// Ort ist schon bekannt (war ich schon, oft da): als Empfehlung seltener.
  bool knows(LoclSpot s) => been.contains(s.id);

  /// Wie gut passt ein Event? 0–10. Abgewählte Arten: siehe [hidesEvent].
  double fitEvent(LoclEvent e, LoclSpot? s) {
    if (isEmpty) return 0;
    final kind = EventKind.of(e).id;
    var v = sat(eventKinds[kind]) * 5;
    if (interestsInText('${e.title} ${e.category ?? ''}').intersection(interests).isNotEmpty) v += 2;
    if (s != null) v += fitSpot(s) * 0.35;
    return v.clamp(0.0, 10.0);
  }

  bool hidesEvent(LoclEvent e) => !off && hiddenEventKinds.contains(EventKind.of(e).id);

  /// Aktivität: Interessen und Ort. 0–10.
  double fitMeetup(LoclMeetup m, LoclSpot? s) {
    if (isEmpty) return 0;
    var v = math.min(3, meetupInterests(m).intersection(interests).length) * 2.0;
    if (s != null) v += fitSpot(s) * 0.5;
    return v.clamp(0.0, 10.0);
  }

  /// Gruppe: Themen der Gruppe gegen Interessen und Kategorien, die du magst. 0–10.
  double fitGroup(LoclGroup g) => fitTopics(groupInterests(g));

  /// Themen (Interessen-Namen) gegen Interessen und Kategorien. 0–10.
  double fitTopics(Set<String> topics) {
    if (isEmpty) return 0;
    var v = math.min(3, topics.intersection(interests).length) * 2.0;
    for (final e in categoryInterests.entries) {
      if (e.value.intersection(topics).isNotEmpty) v += sat(cats[e.key]) * 2;
    }
    return v.clamp(0.0, 10.0);
  }

  /// Liste: wie viele ihrer Orte zu dir passen (Mittel der besten 5). 0–10.
  double fitList(LoclList l, LoclSpot? Function(String id) spotOf) {
    if (isEmpty) return 0;
    final fits = <double>[
      for (final id in l.spotIds.take(40))
        if (spotOf(id) case final s?) fitSpot(s) else if (want.contains(id)) 6,
    ]..sort((a, b) => b.compareTo(a));
    if (fits.isEmpty) return 0;
    final top = fits.take(5).toList();
    return top.reduce((a, b) => a + b) / top.length;
  }

  /// Ein Grund für die Karte, nur der stärkste, nie Zahlen. null = keiner.
  String? reason(LoclSpot s) {
    if (isEmpty || dismissed.contains(s.id)) return null;
    if (want.contains(s.id)) return 'Will ich hin';
    final sub = tasteSub(s.info?.type, s.info?.typeLabel);
    if (sub != null && cuisines.contains(sub)) return 'Weil du ${subLabel(sub)} magst';
    if (been.contains(s.id)) return null;
    if (sub != null && sat(subs[sub]) >= 0.4 && subLabel(sub) != null) return 'Weil du ${subLabel(sub)} magst';
    final hit = spotInterests(s).intersection(interests);
    if (hit.isNotEmpty && sat(cats[s.category]) >= 0.25) return 'Weil du ${hit.first} magst';
    return null;
  }

  /// Ähnlichkeit zweier Profile 0–1 (Kosinus über Unterarten).
  double similarity(Taste o) {
    double dot = 0, a = 0, b = 0;
    for (final e in subs.entries) {
      if (e.value <= 0) continue;
      a += e.value * e.value;
      final w = o.subs[e.key] ?? 0;
      if (w > 0) dot += e.value * w;
    }
    for (final v in o.subs.values) {
      if (v > 0) b += v * v;
    }
    return a == 0 || b == 0 ? 0 : dot / math.sqrt(a * b);
  }

  /// Für "Was dale über dich weiß": die stärksten Unterarten mit Namen.
  List<String> topSubs({int n = 6}) {
    final l = subs.entries.where((e) => e.value > 0 && subLabel(e.key) != null).toList()..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in l.take(n)) subLabel(e.key)!];
  }

  List<String> topEventKinds({int n = 4}) {
    final l = eventKinds.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final e in l.take(n))
        if (EventKind.all.where((k) => k.id == e.key).firstOrNull case final k?) k.label,
    ];
  }
}

/// Wie stark "Passt zu dir" je Bereich zählt, auf der Skala des jeweiligen
/// Rankings (Startwerte aus dem Konzept, hier an einer Stelle justierbar).
abstract final class TasteWeights {
  /// Home Karte/Blatt (LiveNow.rank, Skala wie Qualität × 2,5): ~25 %.
  static const home = 2.5;

  /// Home, wenn wenig los ist (Top-Spot-Mix): Rang 0–12, dazu bis 8.
  static const homeQuiet = 0.8;

  /// Events (rankEvent): ~40 %.
  static const events = 3.5;

  /// Aktivitäten (rankMeetup, Freund = 40): wie früher Interessen (bis 9), jetzt bis 15.
  static const meetups = 1.5;

  /// Entdecken Top Spots (topScore 0–10 + Boost): ~25 %, Qualität bleibt Chef.
  static const discover = 0.45;

  /// Listen "Für dich" (Likes/Frische ~0–10): ~60 %.
  static const lists = 1.2;

  /// Gruppen-Vorschläge.
  static const groups = 1.0;
}

/// Höchstens [maxRun] gleiche Schlüssel hintereinander (nicht 5 Italiener),
/// Reihenfolge sonst so stabil wie möglich.
List<T> diversify<T>(List<T> items, String? Function(T) keyOf, {int maxRun = 2}) {
  final rest = [...items];
  final out = <T>[];
  while (rest.isNotEmpty) {
    var pick = 0;
    if (out.length >= maxRun) {
      final last = [for (final x in out.skip(out.length - maxRun)) keyOf(x)];
      if (last.first != null && last.every((k) => k == last.first)) {
        final i = rest.indexWhere((x) => keyOf(x) != last.first);
        if (i > 0) pick = i;
      }
    }
    out.add(rest.removeAt(pick));
  }
  return out;
}

/// Unterart eines Ortes aus OSM-/Google-Art und deutschem Namen der Art.
/// Küchen werden zu den Schlüsseln aus dem Onboarding zusammengefasst.
String? tasteSub(String? kind, String? label) {
  final k = (kind ?? '').toLowerCase();
  final l = (label ?? '').toLowerCase();
  final t = '$k $l';
  if (t.trim().isEmpty) return null;
  bool has(String re) => RegExp(re).hasMatch(t);
  if (has(r'restaurant|pizz|imbiss|kebab|döner|food|diner|sushi|ramen|bistro|italienisch|bayerisch|asiatisch|indisch|orientalisch|veggie|burger|franz')) {
    if (has(r'vegan|vegetar|veggie')) return 'veggie';
    if (has(r'ital|pizz')) return 'italienisch';
    if (has(r'bayer|bavar|deutsch|german|österreich|austrian|regional|wirtshaus')) return 'bayerisch';
    if (has(r'asia|vietnam|thai|japan|sushi|chines|korean|korea|ramen')) return 'asiatisch';
    if (has(r'indi[as]')) return 'indisch';
    if (has(r'türk|turk|griech|greek|liban|leban|persi|orient|middle_eastern|arab|kebab|döner|doner|mediterr|israel|syr')) return 'orientalisch';
    if (has(r'burger|steak|american|amerikan')) return 'burger';
    if (has(r'franz|french')) return 'franzoesisch';
    if (has(r'spani|mexi|latin|peru|tapas')) return 'latino';
    return 'restaurant';
  }
  if (has(r'\bsee\b|lake|badesee|beach|strand|public_bath|swimming|schwimm|freibad')) return 'baden';
  if (has(r'beer_garden|biergarten')) return 'biergarten';
  if (has(r'park|garden|garten')) return 'park';
  if (has(r'museum')) return 'museum';
  if (has(r'gallery|galerie')) return 'galerie';
  if (has(r'theater|theatre|opera|comedy|concert|philharmon|kabarett')) return 'buehne';
  if (has(r'movie|kino')) return 'kino';
  if (has(r'night_club|club|dance')) return 'club';
  if (has(r'cocktail|wine|wein|lounge')) return 'cocktail';
  if (has(r'pub|kneipe|brewpub|irish')) return 'kneipe';
  if (has(r'\bbar\b')) return 'bar';
  if (has(r'bakery|bäcker|konditor')) return 'baeckerei';
  if (has(r'ice_cream|eis')) return 'eis';
  if (has(r'coffee|café|cafe|kaffee|rösterei|brunch|breakfast')) return 'cafe';
  if (has(r'climbing|boulder|kletter')) return 'bouldern';
  if (has(r'gym|fitness|yoga')) return 'fitness';
  if (has(r'sauna|spa|wellness')) return 'sauna';
  return k.isEmpty ? null : k;
}

/// Deutscher Name für "Weil du … magst". null = kein guter Satz möglich.
String? subLabel(String sub) => const {
      'italienisch': 'Italienisch',
      'bayerisch': 'Bayerisch',
      'asiatisch': 'asiatisches Essen',
      'indisch': 'indisches Essen',
      'orientalisch': 'orientalisches Essen',
      'veggie': 'veggie Küche',
      'burger': 'Burger',
      'franzoesisch': 'französische Küche',
      'latino': 'Tapas & Latino',
      'baden': 'Baden',
      'biergarten': 'Biergärten',
      'park': 'Parks',
      'museum': 'Museen',
      'galerie': 'Galerien',
      'buehne': 'Bühnen',
      'kino': 'Kino',
      'club': 'Clubs',
      'cocktail': 'Cocktails & Wein',
      'kneipe': 'Kneipen',
      'bar': 'Bars',
      'baeckerei': 'gute Bäckereien',
      'eis': 'Eis',
      'cafe': 'Cafés',
      'bouldern': 'Bouldern',
      'fitness': 'Sport',
      'sauna': 'Sauna',
    }[sub];
