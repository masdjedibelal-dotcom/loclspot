import '../data/analytics.dart';
import 'dart:async';
import 'dart:math' as math;
import '../data/locl_store.dart' show distanceKm;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/quiet_picks.dart';
import '../data/scoring.dart';
import '../data/start_areas.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import '../widgets/coach.dart';
import '../widgets/home_parts.dart';
import '../widgets/event_kinds.dart';
import '../widgets/today_parts.dart';
import '../widgets/spot_map.dart';
import 'shell_screen.dart';

/// Home (Belal 15.12.): nur noch die Karte mit Blatt. Oben schweben Logo,
/// Glocke, Postfach und die Filter-Leiste (Tag planen nur in Entdecken)
/// und Stimmungen. Unten liegt das Blatt "Heute in …": zugeklappt die Karte
/// zum ausgewählten Pin, hochgezogen die ganze Liste (Aktivitäten, Events,
/// Spots, höchstens 8). Momente stehen als Foto im Pin und auf der Karte.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// "Bist du hier?"-Blatt automatisch zeigen (in Widget-Tests aus).
  static bool askHere = true;

  /// Storys laufen im Feed von selbst durch (in Tests aus).
  static bool autoplay = true;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// true, solange Home die Karte zeigt (die Tab-Leiste wird dann klein).
final homeMapOpen = ValueNotifier<bool>(false);

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  /// Ruhig-Modus nur beim Wechsel melden (Statistik).
  bool? _trackedQuiet;
  bool _tourAsked = false;
  // Für die Tour: leere App bekommt eine eigene Fassung (Belal 15.12.).
  bool _quietNow = false;
  HomeFilter _filter = HomeFilter.forYou;
  bool _newArea = false;
  String? _focus;

  /// Stimmung aus der Lust-Leiste (Draußen, Essen, …) oder null = alles.
  String? _mood;
  Set<String>? get _moodCats => _mood == null ? null : LustBar.moodCategories[_mood];
  bool _moodOk(LoclSpot? s) => _moodCats == null || (s != null && _moodCats!.contains(s.category));

  List<String> _homeIds = const [];
  List<TodayEntry> _homeEntries = const [];

  /// Spots, die gerade als Pin auf der Karte stehen (Reihenfolge der Karte).
  List<String>? _shown;

  /// Reihenfolge des Blatts in der zuletzt gesuchten Gegend (bleibt fest).
  List<String> _areaOrder = const [];

  /// Umkreis des Jetzt-Feeds (km), änderbar im Abschnittskopf.
  final double _radius = feedRadiusKm;

  @override
  void initState() {
    super.initState();
    _sheet.addListener(_onSheet);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final store = context.store;
      store.ensureInfo(store.nearby.take(20).toList(), prefetch: true);
      // Wetter für Top Spots und "Passt gerade" (Belal 14.12.).
      unawaited(store.loadWeather());
      if (!mounted) return;
      _loadReach();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sheet.removeListener(_onSheet);
    _mapStill.dispose();
    _sheet.dispose();
    _pager.dispose();
    _dot.dispose();
    super.dispose();
  }

  /// Belal 15.12. nachts (Build 87): Nach dem Schließen einer Browser-Ansicht
  /// bzw. Zurückkehren in die App stand das Blatt von selbst halb offen und
  /// die Karte reagierte komisch (Standbild statt Karte). Ursache: die
  /// Bildschirmhöhe ändert sich kurz, damit auch die Ruhehöhe [_peek] als
  /// Anteil, das Blatt bleibt aber beim alten Anteil stehen. Jetzt: wer das
  /// Blatt nicht ganz offen hatte, bekommt es wieder zugeklappt.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _resettleSheet();
  }

  double? _lastPeek;

  void _resettleSheet() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_sheet.isAttached) return;
      if (_sheet.size < _sheetMax - 0.05 && (_sheet.size - _peek).abs() > 0.001) _sheet.jumpTo(_peek);
      _onSheet();
    });
  }

  /// Spots, zu denen wir schon gefragt haben ("Bist du gerade hier?").
  final Set<String> _hereAsked = {};

  /// Der Spot, an dem ich gerade bin (unter 80 m), falls noch nicht gefragt.
  /// "Bist du gerade bei …?" als kleines Blatt von unten (Belal 13.12.),
  /// nicht mehr als Banner. Höchstens einmal pro Ort und Sitzung.
  void _maybeAskHere(LiveNow live) {
    if (!HomeScreen.askHere || _hereOpen || context.store.loading || Tour.busy) return;
    final here = _hereSpot();
    if (here == null) return;
    _hereOpen = true;
    _hereAsked.add(here.id);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) {
        _hereOpen = false;
        return;
      }
      HapticFeedback.mediumImpact();
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (_) => _HereSheet(spot: here, live: live),
      );
      _hereOpen = false;
    });
  }

  bool _hereOpen = false;

  LoclSpot? _hereSpot() {
    final store = context.store;
    if (!store.hasLocation || !store.signedIn) return null;
    LoclSpot? best;
    for (final s in store.located) {
      final d = s.distanceKm;
      if (d == null || d > 0.08 || !s.hasName || _hereAsked.contains(s.id) || store.hasVisitedToday(s.id) || !store.mayAskHere(s.id)) continue;
      if (best == null || d < best.distanceKm!) best = s;
    }
    return best;
  }

  // ---------------------------------------------------------------- Filter

  bool _today(DateTime? t) {
    final now = context.store.now;
    if (t == null) return true;
    return t.year == now.year && t.month == now.month && t.day == now.day;
  }

  /// Passt eine Aktivität zum gewählten Filter?
  bool _meetupOk(LoclMeetup m) {
    final store = context.store;
    if (_moodCats != null && !_moodOk(m.spotId == null ? null : store.spot(m.spotId!))) return false;
    return switch (_filter) {
      HomeFilter.forYou => true,
      HomeFilter.myGroups => m.groupId != null && store.isMember(m.groupId!),
      HomeFilter.withFriends => [m.host, ...m.joiners].any((p) => store.following.contains(p.id)),
      HomeFilter.today => _today(m.startsAt),
      // Allein hin: offen für neue Leute, keine Freunde nötig, noch Platz.
      HomeFilter.alone => !m.isFull && (m.groupId == null || !store.isMember(m.groupId!)),
    };
  }

  /// Passt ein Ort zum Filter? (über Freunde, Aktivitäten und Events dort)
  bool _spotOk(LoclSpot s, LiveNow live) {
    if (!_moodOk(s)) return false;
    final store = context.store;
    final here = [
      for (final m in store.feedMeetups)
        if (m.spotId == s.id) m
    ];
    return switch (_filter) {
      HomeFilter.forYou => true,
      HomeFilter.myGroups => here.any((m) => m.groupId != null && store.isMember(m.groupId!)),
      HomeFilter.withFriends => (live.friends[s.id]?.isNotEmpty ?? false),
      HomeFilter.today => here.any((m) => _today(m.startsAt)) || live.eventToday(s.id) || live.present(s.id) > 0,
      HomeFilter.alone => here.any((m) => !m.isFull) || live.present(s.id) >= 3,
    };
  }

  /// EINE Regel für Feed und Karte: welche Spots überhaupt in Frage kommen
  /// (Filter, Name bekannt, keine Ketten/Fast Food, keine Kinos ohne Grund).
  /// Der Feed nimmt davon die in Reichweite, die Karte die im Ausschnitt.
  List<LoclSpot> _pool(LiveNow live) {
    final store = context.store;
    // "Nicht mein Ding" (Personalisierung 16.12.) kommt nirgends mehr.
    return store.located.where((s) => s.hasName && !store.isDismissed(s.id) && (live.showsUp(s) || !s.isVenue) && _spotOk(s, live)).toList();
  }

  /// Größere Reichweite (Auto): Spots bis dorthin aus der Datenbank holen und
  /// für die nächsten Kandidaten Name/Bewertung laden.
  Future<void> _loadReach() async {
    final store = context.store;
    if (_radius > 2) await store.loadArea(_radius);
    if (!mounted) return;
    final cand = store.located.where((s) => s.info == null && (s.distanceKm ?? 99) <= _radius).toList()
      ..sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
    await store.ensureInfo(cand.take(24).toList(), prefetch: true);
  }

  /// Orte für "Was geht gerade?" mit Stufenleiter, damit es nie leer ist:
  /// 1. Orte mit Grund im Umkreis, 2. Umkreis auf 5 km, 3. beste Orte
  /// (eigene Bewertung, offen, keine Ketten) mit kleinem Plus (K4).
  // ignore: unused_element
  (List<LoclSpot>, String?, Set<String>) _places(LiveNow live, {Set<String> skip = const {}, bool quiet = false}) {
    double d(LoclSpot s) => s.distanceKm ?? 99;
    // Belal 15.12. (Build 76): bei wenig Leben unter "Gerade offen und gut"
    // nur die Top Spots der Umgebung (dieselbe Rangfolge wie in Entdecken),
    // die gerade offen sind und zur Tageszeit passen. Keine Kneipe am
    // Vormittag, nur weil dort ein Moment hängt, und keine Events.
    if (quiet) {
      // Belal 15.12. abends: im Karussell standen spätabends nur 2 Orte.
      // Jetzt immer 5-7: erst nah, dann weiter weg auffüllen.
      final list = _personal(_fillTo(_quietTop10(skip, _reach), skip, 7));
      return (list, null, {for (final s in list) s.id});
    }
    final pool = _pool(live).where((s) => !skip.contains(s.id)).toList();
    int byRank(LoclSpot a, LoclSpot b) => live.rank(b).compareTo(live.rank(a));
    var list = pool.where((s) => live.showsUp(s) && (d(s) <= _radius || (live.friends[s.id]?.isNotEmpty ?? false))).toList()..sort(byRank);
    String? note;
    if (list.length < 3 && _radius < 5) {
      final wider = pool.where((s) => live.showsUp(s) && d(s) <= 5).toList()..sort(byRank);
      if (wider.length > list.length) {
        list = wider;
        note = 'Wenig los · Umkreis auf 5 km erweitert';
      }
    }
    // Orte mit echtem Leben zuerst, aber höchstens 4: der Rest kommt aus den
    // Top Spots (sonst standen vorne beliebige Orte, an denen nur jemand ist).
    if (list.length > 4) list = list.take(4).toList();
    final best = <String>{};
    // Belal 13.12.: immer 8-12 Orte. Fehlen welche, füllen die Top Spots auf.
    // Belal 14.12. abends: Mix aus jeder Kategorie (je die 1–2 besten), nur
    // was jetzt offen ist und noch mindestens 1 Std. offen bleibt, gewichtet
    // nach Tageszeit (um 22 Uhr kein Museum). Siehe quiet_picks.dart.
    if (list.length < 10 && (_filter == HomeFilter.forYou || _filter == HomeFilter.alone)) {
      final n = 10 - list.length;
      final have = {for (final s in list) s.id};
      // Belal 15.12. (Build 86): "Entdecken ist besser als hier vorne". Darum
      // dieselbe Quelle wie die Top Spots in Entdecken (cityList je Kategorie).
      final reach = _reach;
      var extra = _quietTop10({...skip, ...have}, reach).take(n).toList();
      if (extra.length < 5) extra = _quietTop10({...skip, ...have}, 3.75).take(n).toList();
      for (final s in extra) {
        best.add(s.id);
      }
      list = [...list, ...extra];
      if (list.length == best.length && list.isNotEmpty) note = 'Gerade ruhig, aber diese Spots haben offen.';
      if (list.length < 7) {
        final more = _fillTo(list, skip, 7);
        best.addAll(more.skip(list.length).map((s) => s.id));
        list = more;
      }
    }
    return (_personal(list.take(12).toList()), note, best);
  }

  /// Personalisierung (16.12.): höchstens 2 gleiche Unterarten
  /// hintereinander, und einer der ersten 5 Plätze ist "Mal was Neues"
  /// (guter Ort außerhalb deines Geschmacks), sobald das Profil trägt.
  List<LoclSpot> _personal(List<LoclSpot> list) {
    final store = context.store;
    final taste = store.taste;
    store.tasteNovel = {};
    if (taste.isEmpty) return list;
    var out = diversify(list, (s) => tasteSub(s.info?.type, s.info?.typeLabel));
    if (taste.signals >= 5 && out.length >= 5 && !out.take(5).any((s) => taste.fitSpot(s) < 1.5)) {
      final i = out.indexWhere((s) => taste.fitSpot(s) < 1.5 && !taste.knows(s), 5);
      if (i > 0) {
        final n = out.removeAt(i);
        out = [...out]..insert(4, n);
        store.tasteNovel = {n.id};
      }
    }
    return out;
  }

  /// Füllt [list] mit den besten offenen Orten auf [n] auf, Umkreis wächst
  /// von 3,75 auf 6 km (spätabends hat in der Nähe oft wenig offen).
  List<LoclSpot> _fillTo(List<LoclSpot> list, Set<String> skip, int n) {
    var out = list;
    for (final km in const [3.75, 6.0]) {
      if (out.length >= n) break;
      final have = {...skip, for (final s in out) s.id};
      out = [...out, ..._quietTop10(have, km).take(n - out.length)];
    }
    return out;
  }

  /// Top Spots je Kategorie wie in Entdecken (store.cityList, ohne neue
  /// Google-Abfragen), dann gemischt nach Tageszeit, Wetter und "noch offen".
  /// Draußen zählt wie in Entdecken weiter (bis 5 km mit dem Rad).
  /// Umkreis für die Gesamtliste: so weit, bis genug wirklich gute Orte
  /// darin liegen (dichtes Viertel klein, Stadtrand größer).
  double get _reach => context.store.reachKm(context.store.lat, context.store.lng, want: 12);

  List<LoclSpot> _quietTop10(Set<String> skip, double km) {
    final store = context.store;
    final rank = <String, double>{};
    final pool = <LoclSpot>[];
    for (final cat in const ['cafe', 'food', 'bar', 'nightlife', 'culture', 'sport', 'outdoor']) {
      if (!(_moodCats?.contains(cat) ?? true)) continue;
      final l = store.cityList(cat, n: 12, maxKm: cat == 'outdoor' ? (km < 5 ? 5 : km) : km, walk: true);
      for (var i = 0; i < l.length; i++) {
        if (skip.contains(l[i].id)) continue;
        if (store.isDismissed(l[i].id)) continue;
        rank.putIfAbsent(l[i].id, () => (12 - i).toDouble() + store.taste.fitSpot(l[i]) * TasteWeights.homeQuiet + store.socialScore('spot', l[i].id));
        pool.add(l[i]);
      }
    }
    return quietTopSpots(pool, store.now, max: 10, weather: store.weather, base: (s) => rank[s.id] ?? 0, allowLook: true);
  }

  /// Aktivitäten für "Mach mit": offen, passend zum Filter, nicht meine
  /// eigenen/zugesagten (die stehen unter der Glocke). Höchstens 2 gleiche
  /// Arten hintereinander.
  List<LoclMeetup> _acts(LiveNow live) {
    final store = context.store;
    final now = store.now;
    final list = [
      for (final m in store.feedMeetups)
        if (!m.isFull && !store.joinedMeetup(m) && _meetupOk(m) && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))))) m
    ]..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    final out = <LoclMeetup>[];
    final rest = [...list];
    while (rest.isNotEmpty) {
      var i = 0;
      if (out.length >= 2 && out[out.length - 1].activity == out[out.length - 2].activity) {
        final j = rest.indexWhere((m) => m.activity != out.last.activity);
        if (j > 0) i = j;
      }
      out.add(rest.removeAt(i));
    }
    return out;
  }

  // ------------------------------------------------------- Leere App

  /// Wenig los (Belal 14.12.): unter 3 Aktivitäten, unter 3 frischen Momenten
  /// in der Nähe und unter 5 Leuten an Orten. Dann zeigt Home, was man heute
  /// trotzdem machen kann (Plan mir den Tag, Events, gute offene Orte,
  /// dale-Treffen, eine dale-Liste). Wirkt auch mit dem Test-Schalter "App leer".
  bool _isQuiet(LiveNow live, List<LoclMeetup> acts) {
    final store = context.store;
    final now = store.now;
    final moments = store.moments.where((m) => now.difference(m.createdAt).inHours < 6 && (store.spot(m.spotId)?.distanceKm ?? 99) <= 3).length;
    var people = 0;
    for (final p in live.people.values) {
      people += p.length;
    }
    return acts.length < 3 && moments < 3 && people < 5;
  }

  /// Events von heute; gibt es kaum welche, die der Woche.
  (List<LoclEvent>, String) _quietEvents() {
    final store = context.store;
    final now = store.now;
    final live = LiveNow.of(store);
    int byRank(LoclEvent a, LoclEvent b) => live.rankEvent(b).compareTo(live.rankEvent(a));
    final today = store.events.where((e) => eventInRange(e, 'Heute', now)).toList()..sort(byRank);
    if (today.length >= 2) return (today, 'Events heute');
    final week = store.events.where((e) => eventInRange(e, 'Diese Woche', now)).toList()..sort(byRank);
    return (week, 'Events diese Woche');
  }

  @override
  Widget build(BuildContext context) {
    final live = LiveNow.of(context.store);
    // Belal 15.12.: Home ist nur noch die Karte mit dem Blatt darunter.
    // Kein Umschalter Feed/Karte mehr, keine eigene Momente-Reihe.
    return Scaffold(backgroundColor: LoclColors.cream, body: _buildHome(live));
  }

  // ---------------------------------------------------------------- Kopf

  Widget _iconBadge({required IconData icon, required String label, required int count, required VoidCallback onTap, bool dotOnly = false}) =>
      Stack(clipBehavior: Clip.none, children: [
        RoundIconButton(icon: icon, label: label, onPressed: onTap, background: Colors.transparent, size: 48),
        if (count > 0 && dotOnly)
          Positioned(
            right: 4,
            top: 4,
            child: IgnorePointer(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 1.5)),
              ),
            ),
          )
        else if (count > 0)
          Positioned(
            right: 0,
            top: 0,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 16),
                height: 16,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration:
                    BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(8), border: Border.all(color: LoclColors.white, width: 1.5)),
                child: Text(count > 9 ? '9+' : '$count', style: LoclType.meta.copyWith(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
            ),
          ),
      ]);

  // ---------------------------------------------------------------- Karte

  Widget _map(LiveNow live, {EdgeInsets padding = EdgeInsets.zero, String? highlight}) {
    final store = context.store;
    return SpotMap(
      // Belal 14.12. abends: ruhige Orte nur, wenn sie noch mindestens 1 Std.
      // offen haben (um 22 Uhr kein Museum). Orte mit Leben bleiben immer.
      // Belal 15.12. (Build 86): Pins und Blatt zeigen immer dieselben Orte.
      // Vorher kam z. B. der Königsplatz als "Beliebt"-Pin dazu, stand aber
      // nicht im Blatt. Neue Gegenden kommen über das Blatt (Kartenmitte).
      // Belal 16.12. nachts (Build 107): Das Blatt zeigte "Alle 8", auf der
      // Karte stand nur "Du". Die Orte kamen aus _pool, und dort fehlen z. B.
      // Event-Orte (Alte Utting) und Top Spots, die nur übers Blatt kommen.
      // Jetzt stehen genau die Orte aus dem Blatt drauf, direkt aus dem Store.
      spots: [
        for (final id in {..._homeIds, if (_focus != null) _focus!})
          if (store.spot(id) case final s? when s.lat != null && s.lng != null) s
      ],
      // Alle Orte als kleine Punkte mit Atem-Hof, nur der ausgewählte groß
      // mit Titel und Art (wie oben auf seiner Karte im Blatt).
      labels: {
        for (final e in _homeEntries)
          if (e.spot != null) e.spot!.id: todayLabel(context, e),
      },
      // Event-Orte zeigen das Bild der Event-Art (Festival, Weihnachtsmarkt …).
      iconFor: (s) {
        for (final e in _homeEntries) {
          if (e.event != null && e.spot?.id == s.id) return EventKind.of(e.event!).icon;
        }
        return null;
      },
      pins: live.pins,
      heat: store.heat,
      bubbles: [
        for (final m in store.feedMeetups)
          if (m.spotId == null && m.areaLat != null && m.areaLng != null && _meetupOk(m))
            MapBubble(
              id: m.id,
              lat: m.areaLat!,
              lng: m.areaLng!,
              label: '${m.activity ?? 'Aktivität'}${m.startsAt != null ? ' · ${hm(m.startsAt!.toLocal())}' : ''}',
              onTap: () => showMeetup(context, m),
            ),
      ],
      // Freunde, die ihren Standort teilen und gerade an keinem Spot posten.
      friends: [
        for (final f in store.friendLocations)
          if (!store.moments.any((m) => m.author.id == f.person.id && store.now.difference(m.createdAt).inMinutes < 120)) f,
      ],
      onFriendTap: (p) => LoclRoutes.person(context, p),
      onMissingImages: (v) => store.ensureCovers(v),
      center: (store.lat, store.lng),
      me: store.me,
      myPosition: store.hasLocation ? (store.lat, store.lng) : null,
      focus: _focus,
      highlight: highlight,
      still: _mapStill,
      padding: padding,
      // Belal 15.12.: aufgeräumt wie die Liste. Höchstens 10 Pins (Top 10), und zwar
      // zuerst genau die Orte aus dem Blatt.
      maxPins: 10,
      prefer: _homeIds,
      onSpotTap: _pickSpot,
      // Ist wenig los, stehen die besten Ziele der Gegend vorne (Sterne mal
      // Bewertungen, Bar/Café/Bühne vor Restaurant), nicht irgendwelche.
      rank: (s) => live.rank(s) + destinationScore(s) * 3 + store.mapBoost(s) * 2,
      // Belal 15.12. abends (Build 83): Das Blatt folgt der Karte nur, wenn
      // DU sie verschiebst. Vorher meldete auch das automatische Einpassen
      // eine "neue Gegend": Liste -> Karte passt sich an -> Liste folgt dem
      // neuen Ausschnitt -> Karte passt sich wieder an ... jede Sekunde.
      // Belal 15.12. 21:17: beim Verschieben NICHT live aktualisieren. Es
      // erscheint "In diesem Bereich suchen"; erst der Tipp lädt den
      // Ausschnitt (onLoadArea) und stellt Pins und Blatt um (onVisible).
      searchButton: true,
      // Danach gehört der Ausschnitt dir: nicht mehr einpassen.
      // "Zu mir" schaltet das Einpassen wieder ein.
      fit: !_explored,
      onAreaChanged: (la, ln) {
        _area = (la, ln);
        store.exploreArea(la, ln);
      },
      onLoadArea: (south, west, north, east) {
        _newArea = true;
        // Mitte des gesuchten Bereichs: daran füllt das Blatt auf 8 Orte auf
        // (PR 76). Mit "In diesem Bereich suchen" (PR 75) meldet die Karte
        // die neue Gegend nur hier, nicht über onAreaChanged.
        _area = ((south + north) / 2, (west + east) / 2);
        return store.loadBox(south, west, north, east);
      },
      onVisible: (v) {
        store.ensureInfo(v.where((s) => !s.hasName).toList());
        store.ensureCovers(v);
        // Neue Gegend ("Hier schauen"): das Blatt zeigt ab jetzt die Orte
        // dieses Ausschnitts, Auswahl zurück auf den ersten.
        final reset = _newArea;
        _newArea = false;
        // Belal 16.12. nachts (Video 23:26): Nach "In diesem Bereich suchen"
        // sprang das Karussell beim Wischen zurück. Jede Auswahl legt die
        // Pins neu (ausgewählter Ort zuerst), das meldete hier eine "neue"
        // Reihenfolge, das Blatt sortierte sich um und das Karussell sprang
        // auf die neue Stelle der Auswahl. Jetzt stellt nur die Suche selbst
        // das Blatt um; danach bleibt die Liste fest, bis du wieder suchst.
        if (!reset) return;
        final ids = v.map((s) => s.id).take(8).toList();
        setState(() {
          _shown = ids;
          _areaOrder = const [];
          _explored = true;
          _focus = null;
        });
      },
    );
  }

  /// Tipp auf einen Pin: Pin hervorheben, Blatt zuklappen, seine Karte
  /// liegt dann oben im Blatt.
  /// Karte in der offenen Liste angetippt: auswählen, Blatt bleibt offen.
  void _select(String id) {
    if (id == _focus) return;
    HapticFeedback.selectionClick();
    setState(() => _focus = id);
  }

  void _pickSpot(LoclSpot s) {
    HapticFeedback.selectionClick();
    setState(() => _focus = s.id);
    _closeSheet();
  }

  /// Zugeklappt: Karten seitlich wischen, Ort für Ort (Belal 15.12. abends,
  /// wie früher das Karussell). Die Karte fährt zum jeweiligen Pin.
  // Belal 15.12. abends (Build 85): die nächste Karte muss deutlich
  // hervorschauen, sonst merkt niemand, dass man seitlich wischen kann.
  final _pager = PageController(viewportFraction: 0.82);

  /// Einmal pro App-Start wippt das Karussell kurz an (zeigt: hier wischen).
  static bool _nudged = false;

  void _nudge(int count) {
    if (_nudged || !HomeScreen.autoplay || count < 2 || context.store.loading) return;
    _nudged = true;
    Future.delayed(const Duration(milliseconds: 900), () async {
      if (!mounted || !_pager.hasClients || _swiping || _mapStill.value) return;
      final start = _pager.offset;
      _syncingPage = true;
      await _pager.animateTo(start + 64, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      if (mounted && _pager.hasClients && !_swiping) {
        await _pager.animateTo(start, duration: const Duration(milliseconds: 420), curve: Curves.easeInOutCubic);
      }
      _syncingPage = false;
    });
  }

  bool _swiping = false;

  /// Aktueller Punkt unter dem Karussell (ändert sich schon beim Wischen).
  final _dot = ValueNotifier<int>(0);

  void _onPage(List<TodayEntry> entries, int i) {
    if (_syncingPage || i >= entries.length) return;
    final id = entries[i].spot?.id;
    if (id == null || id == _focus) return;
    HapticFeedback.selectionClick();
    setState(() => _focus = id);
  }

  bool _syncingPage = false;

  /// Pin getippt oder Auswahl von außen geändert: Karussell auf diese Karte.
  void _syncPage(List<TodayEntry> entries, String? selected) {
    final i = entries.indexWhere((e) => e.spot?.id == selected);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_pager.hasClients || _swiping) return;
      final cur = _pager.page?.round() ?? 0;
      final target = i < 0 ? 0 : i;
      if (cur == target) return;
      _syncingPage = true;
      if ((cur - target).abs() > 2) {
        _pager.jumpToPage(target);
      } else {
        await _pager.animateToPage(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
      }
      _syncingPage = false;
    });
  }

  void _closeSheet() {
    if (_list?.hasClients ?? false) _list!.jumpTo(0);
    if (_sheet.isAttached) _sheet.animateTo(_peek, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  void _toggleSheet() {
    if (!_sheet.isAttached) return;
    final open = _sheet.size > _peek + 0.05;
    if (open && (_list?.hasClients ?? false)) _list!.jumpTo(0);
    _sheet.animateTo(open ? _peek : _sheetMax, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  }

  final _sheet = DraggableScrollableController();

  // Flüssig-Paket 2 (Belal 15.12.): Wird das Blatt hochgezogen oder ist es
  // offen, zeigt die Karte ihr Standbild. Über der echten (nativen) Karte
  // muss iOS jedes Bild abstimmen, über einem Bild läuft das Blatt flüssig.
  final _mapStill = ValueNotifier<bool>(false);

  void _onSheet() {
    if (!_sheet.isAttached) return;
    final open = _sheet.size > _peek + 0.02;
    if (open && !_mapStill.value) _reveal = true;
    if (!open) _reveal = false;
    _mapStill.value = open;
    // Belal 16.12. nachts: Vom Karussell hochgezogen stand die Liste oben,
    // nicht bei der ausgewählten Karte. Ist das Blatt ganz offen, rollt die
    // Liste einmal zur Auswahl (nur wenn sie nicht ohnehin oben steht).
    if (_reveal && _sheet.size >= _sheetMax - 0.01) {
      _reveal = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _selKey.currentContext;
        if (!mounted || c == null) return;
        Scrollable.ensureVisible(c,
            alignment: 0.15, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
      });
    }
  }

  /// Blatt wurde gerade aufgezogen: einmal zur ausgewählten Karte rollen.
  bool _reveal = false;
  final _selKey = GlobalKey(debugLabel: 'home-selected');

  ScrollController? _list;
  double _peek = 0.34;
  /// Ganz offen endet das Blatt bündig unter der Chip-Leiste (Belal 15.12.,
  /// Build 86: vorher blieb ein Streifen Karte dazwischen sichtbar).
  double _sheetMax = 0.74;

  /// Nach "Hier schauen" oder Verschieben zeigt das Blatt die Orte dieses
  /// Ausschnitts statt der Liste rund um den eigenen Standort.
  bool _explored = false;

  /// Mitte des zuletzt angeschauten Kartenausschnitts (nach Verschieben).
  (double, double)? _area;

  /// Was an einem Ort heute zählt: Event vor Aktivität vor dem Ort selbst.
  TodayEntry _entryFor(LoclSpot s) {
    final store = context.store;
    final now = store.now;
    final e = store.events.where((e) => e.spotId == s.id && eventInRange(e, 'Heute', now)).firstOrNull;
    if (e != null) return TodayEntry.event(e, s);
    final m = store.feedMeetups
        .where((m) => m.spotId == s.id && !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1)))))
        .firstOrNull;
    return m != null ? TodayEntry.meetup(m, spot: s) : TodayEntry.spot(s);
  }

  /// Die EINE Liste des Home: Aktivitäten (dale-Treffen eingeschlossen),
  /// Events von heute, gute offene Orte. Höchstens 8, keine Gruppen.
  /// Die Karte zeigt genau diese Orte als Pins.
  List<TodayEntry> _entries(LiveNow live, List<LoclMeetup> acts, bool quiet) {
    final store = context.store;
    final now = store.now;
    var list = <TodayEntry>[];
    if (_mood == LustBar.events) {
      // Belal 16.12.: "Events" als eigener Filter: die besten Events von
      // heute (gibt es kaum welche, der Woche), höchstens 10.
      list = [
        for (final e in _quietEvents().$1)
          if (store.spot(e.spotId) case final sp? when sp.hasName) TodayEntry.event(e, sp)
      ].take(10).toList();
    } else if (_mood != null && _moodCats != null) {
      // Belal 16.12.: ein Filter zeigt die Top Spots der Kategorie, in der
      // Reihenfolge der Top Spots (mit deinem Geschmack gewichtet), 10 Stück.
      // Der Umkreis wächst, bis genug da sind (um die Kartenmitte, wenn du
      // die Karte verschoben hast).
      final (la, ln) = _explored && _area != null ? _area! : (store.lat, store.lng);
      final seen = <String>{};
      list = [
        for (final c in _moodCats!)
          for (final s in store.bestNear(c, la, ln, n: 10))
            if (seen.add(s.id)) TodayEntry.spot(s)
      ].take(10).toList();
    } else if (_explored && (_shown?.isNotEmpty ?? false)) {
      list = [
        for (final id in _shown!.take(10))
          if (store.spot(id) case final s? when s.hasName) _entryFor(s)
      ];
      // Belal 15.12.: Nach dem Verschieben standen nur 2-3 Orte im Blatt, weil
      // nur die Pins mit Foto im freien Kartenstück zählten. Jetzt füllen die
      // besten offenen Orte rund um die Kartenmitte auf 8 auf.
      if (list.length < 10 && _area != null) {
        final (la, ln) = _area!;
        final have = {for (final e in list) if (e.spot != null) e.spot!.id};
        final near = _pool(live).where((s) => s.lat != null && distanceKm(la, ln, s.lat!, s.lng!) <= 1.2);
        final extra = quietTopSpots(near, now, skip: have, max: 10 - list.length, weather: store.weather, allowLook: true,
            base: (s) => destinationScore(s) + (s.isTop ? math.max(3.0, 8 - s.topRank! * 0.15) : 0) + store.taste.fitSpot(s) * TasteWeights.homeQuiet + store.socialScore('spot', s.id));
        list = [...list, for (final s in extra) _entryFor(s)];
      }
      // Feste Reihenfolge in der gesuchten Gegend: was schon im Blatt stand,
      // bleibt an seiner Stelle, Neues (z. B. sobald Namen geladen sind)
      // kommt hinten dazu. Sonst rutscht die Karte unter dem Finger weg.
      final ids = [for (final e in list) e.spot!.id];
      final order = [for (final id in _areaOrder) if (ids.contains(id)) id, for (final id in ids) if (!_areaOrder.contains(id)) id];
      _areaOrder = order;
      list.sort((a, b) => order.indexOf(a.spot!.id).compareTo(order.indexOf(b.spot!.id)));
    } else {
      final (qEvents, _) = _quietEvents();
      final events = [
        for (final e in qEvents.take(10))
          if (eventInRange(e, 'Heute', now))
            if (store.spot(e.spotId) case final sp? when sp.hasName && _moodOk(sp)) (e, sp)
      ];
      // Belal 17.12.: ohne Filter dieselbe Bewertung wie mit Filter (Bestenliste
      // je Kategorie), nur gemischt: höchstens 3 je Kategorie, Geschlossenes hinten.
      // Vorher kamen bis zu 4 beliebige Orte mit Leuten vorne und dann eine
      // Tageszeit-Mischung, die auch schwache Orte einer Kategorie nahm.
      final places = store.bestMix(store.lat, store.lng, skip: {for (final e in store.events) e.spotId});
      // Orte mit frischem Moment stehen vor den übrigen Orten (auch bei
      // wenig Leben): der Moment ist nur noch hier und im Pin zu sehen.
      final withMoment = _pool(live).where((s) => live.momentsToday(s.id) > 0 && (s.distanceKm ?? 99) <= 3).toList()
        ..sort((a, b) => live.rank(b).compareTo(live.rank(a)));
      // Belal 16.12.: ohne Filter die aktuellen Top 10.
      list = todayEntries(meetups: acts, events: events, spots: [...withMoment.take(3), ...places], spotOf: store.spot, max: 10);
    }
    // Belal 15.12. abends: Reihenfolge bleibt fest, damit man im zugeklappten
    // Blatt seitlich Ort für Ort weiterwischen kann. Nur ein ausgewählter Pin,
    // der nicht in der Liste steht, kommt vorne dazu.
    if (_focus != null) {
      final i = list.indexWhere((e) => e.spot?.id == _focus);
      if (i < 0) {
        if (store.spot(_focus!) case final s? when s.hasName) list.insert(0, _entryFor(s));
      }
    }
    return list;
  }

  Widget _buildHome(LiveNow live) {
    final store = context.store;
    final mq = MediaQuery.of(context);
    final top = mq.padding.top;
    final acts = _acts(live);
    final quiet = _isQuiet(live, acts);
    _quietNow = quiet;
    if (quiet != _trackedQuiet && !store.loading) {
      _trackedQuiet = quiet;
      Analytics.capture('home_shown', {'quiet': quiet, 'activities': acts.length});
    }
    final entries = store.loading ? const <TodayEntry>[] : _entries(live, acts, quiet);
    _homeIds = [
      for (final e in entries)
        if (e.spot != null) e.spot!.id
    ];
    _homeEntries = entries;
    final selected = _focus ?? _homeIds.firstOrNull;
    final district = districtAt(store.lat, store.lng, nearbyCities: [
      for (final s in store.located)
        if ((s.distanceKm ?? 99) < 2 && s.info != null) s.info!.area
    ]);
    // Namen, Titelbilder und Wetter schon laden.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final near = store.located.where((s) => (s.distanceKm ?? 99) <= _radius && !s.hasName).take(12).toList();
      store.ensureInfo(near, prefetch: true);
      if (store.weather == null && !store.loading) unawaited(store.loadWeather());
    });
    _maybeAskHere(live);
    // Einführung einmal nach dem ersten Login, wenn alles geladen ist.
    if (!store.loading && !_tourAsked) {
      _tourAsked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          Tour.maybeStart(context,
              ready: () => mounted && !context.store.loading && (context.findAncestorStateOfType<ShellScreenState>()?.tab ?? 0) == 0, quiet: () => _quietNow);
      });
    }
    // Zugeklappt: Griff, Überschrift und genau eine Karte über der Tab-Leiste.
    // + Punkte unter dem Karussell.
    final peekPx = 50 + TodayCard.height(context) + 10 + _dotsH + tabBarSpace(context);
    _peek = (peekPx / mq.size.height).clamp(0.2, 0.6);
    final barHeight = top + 6 + 44 + 8 + 56;
    _sheetMax = ((mq.size.height - barHeight) / mq.size.height).clamp(_peek + 0.05, 0.92);
    // Ruhehöhe hat sich geändert (Höhe des Bildschirms, Schriftgröße):
    // zugeklapptes Blatt auf die neue Höhe setzen.
    if (_lastPeek != null && (_lastPeek! - _peek).abs() > 0.001) _resettleSheet();
    _lastPeek = _peek;

    return Stack(children: [
      Positioned.fill(child: _map(live, padding: EdgeInsets.only(top: barHeight, bottom: peekPx), highlight: selected)),
      // Weicher Verlauf, damit Logo und Leiste über der Karte lesbar bleiben.
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: barHeight + 20,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.3, 1],
                  colors: [LoclColors.cream, LoclColors.cream.withValues(alpha: 0)]),
            ),
          ),
        ),
      ),
      Positioned(
        right: 14,
        bottom: peekPx + 10,
        child: RoundIconButton(
            icon: DaleIcons.near,
            label: 'Zu mir',
            glass: true,
            onPressed: () => setState(() {
                  _focus = null;
                  _explored = false;
                })),
      ),
      // Blatt offen: durchgehende Fläche hinter Suchfeld und Chips, auch
      // unter den runden Ecken des Blatts, damit keine Karte durchscheint.
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: barHeight + 28,
        child: IgnorePointer(
          child: ValueListenableBuilder<bool>(
            valueListenable: _mapStill,
            builder: (context, open, child) => AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: ColoredBox(color: LoclColors.cream),
            ),
          ),
        ),
      ),
      Positioned(left: 0, right: 0, top: top + 6, child: _topBar()),
      // Eigene Malschicht: Blatt ziehen zeichnet die Karte nicht neu.
      Positioned.fill(
        child: RepaintBoundary(
            child: DraggableScrollableSheet(
          controller: _sheet,
          initialChildSize: _peek,
          minChildSize: _peek,
          maxChildSize: _sheetMax,
          snap: true,
          builder: (_, scroll) {
            _list = scroll;
            return _todaySheet(live, entries, selected, district, scroll);
          },
        )),
      ),
    ]);
  }

  /// Oben über der Karte: Logo, Glocke, Postfach, darunter "Worauf hast du
  /// Lust?" und die Leiste mit "Tag planen" und Stimmungen.
  Widget _topBar() {
    final store = context.store;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 14, 8),
        child: Row(children: [
          const DaleWordmark(size: 28),
          const SizedBox(width: 12),
          // Belal 17.12.: "Tag planen" gibt es nur noch in Entdecken.
          const Spacer(),
          // Liquid Glass (Belal 18.12.): Glocke und Postfach zusammen in einer
          // Glas-Kapsel, wie iOS 26 Knöpfe gruppiert.
          DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), boxShadow: LoclTabBar.shadow(LoclColors.dark).map((b) => b.scale(0.6)).toList()),
            child: LiquidGlass(
              borderRadius: BorderRadius.circular(999),
              milk: 0.6,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _iconBadge(
                  icon: DaleIcons.bell,
                  label: 'Mitteilungen',
                  count: store.newActivity,
                  // Glocke: nur ein Punkt, keine Zahl (Belal 14.12.).
                  dotOnly: true,
                  onTap: () async {
                    if (!await ensureSignedIn(context)) return;
                    if (mounted) LoclRoutes.bell(context);
                  },
                ),
                _iconBadge(
                  icon: DaleIcons.chat,
                  label: 'Postfach',
                  count: store.unreadChats,
                  onTap: () async {
                    if (!await ensureSignedIn(context)) return;
                    if (mounted) await LoclRoutes.inbox(context);
                    if (mounted) unawaited(context.store.loadBadge());
                  },
                ),
              ]),
            ),
          ),
        ]),
      ),
      LustBar(
          showField: false,
          mood: _mood,
          onMood: (m) {
            HapticFeedback.selectionClick();
            if (m != null) unawaited(context.store.loadArea(6));
            setState(() {
              _mood = m;
              // Neue Auswahl: zurück auf die Orte rund um dich, erster Ort gewählt.
              _focus = null;
              _explored = false;
            });
          },
        ),
    ]);
  }

  static const _dotsH = 12.0;

  Widget _carousel(List<TodayEntry> entries, String? selected, LiveNow live) {
    _syncPage(entries, selected);
    _nudge(entries.length);
    final at = entries.indexWhere((e) => e.spot?.id == selected);
    final page = at < 0 ? 0 : at;
    // Punkte nach außen gesetzter Auswahl (Pin-Tipp) nachziehen.
    if (!_swiping && _dot.value != page) WidgetsBinding.instance.addPostFrameCallback((_) => _dot.value = page);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        height: TodayCard.height(context) + 10,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification && n.dragDetails != null) _swiping = true;
            if (n is ScrollEndNotification) {
              _swiping = false;
              // Belal 15.12. nachts (Build 87): Das Karussell hing beim
              // Wischen. Vorher baute schon die Seitenmitte (onPageChanged)
              // das ganze Home samt Karte neu, mitten in der Bewegung. Jetzt
              // erst, wenn die Karte steht.
              if (_pager.hasClients) _onPage(entries, _pager.page?.round() ?? 0);
            }
            return false;
          },
          child: PageView.builder(
            controller: _pager,
            // Karte links bündig, rechts schaut die nächste hervor.
            padEnds: false,
            itemCount: entries.length,
            // Punkte folgen sofort, ohne das Home neu zu bauen.
            onPageChanged: (i) => _dot.value = i,
            itemBuilder: (_, i) {
              final e = entries[i];
              // Eigene Malschicht je Karte: beim Wischen wird nur verschoben.
              return RepaintBoundary(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 0, 10),
                  child: TodayCard(
                    key: ValueKey(e.key),
                    entry: e,
                    live: live,
                    selected: e.spot != null && e.spot!.id == selected,
                    onShow: e.spot == null ? null : () => _pickSpot(e.spot!),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      // Punkte: wie viele Orte, und wo ich gerade bin.
      SizedBox(
        height: _dotsH,
        child: ValueListenableBuilder<int>(
          valueListenable: _dot,
          builder: (_, page, __) => Semantics(
            label: 'Ort ${page + 1} von ${entries.length}, seitlich wischen',
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < entries.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == page ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == page ? LoclColors.pink : LoclColors.ink.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ]),
          ),
        ),
      ),
    ]);
  }

  /// Das Blatt: zugeklappt die Karte zum ausgewählten Pin, hochgezogen die
  /// ganze Liste. Überschrift antippen klappt auf und zu.
  Widget _todaySheet(LiveNow live, List<TodayEntry> entries, String? selected, String? district, ScrollController scroll) {
    final store = context.store;
    Widget card(TodayEntry e) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: TodayCard(
            key: ValueKey(e.key),
            entry: e,
            live: live,
            selected: e.spot != null && e.spot!.id == selected && entries.length > 1,
            onShow: e.spot == null ? null : () => _pickSpot(e.spot!),
            // Belal 15.12. abends: Tipp auf eine Karte der Liste wählt sie
            // sofort aus (Rahmen und Pin), nicht nur die erste.
            onSelect: e.spot == null ? null : () => _select(e.spot!.id),
          ),
        );
    final head = Semantics(
      button: true,
      label: 'Heute in ${district ?? 'deiner Nähe'}. Liste auf- oder zuklappen',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleSheet,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 7),
            Row(children: [
              Expanded(
                child: Text('Heute in ${district ?? 'deiner Nähe'}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.heading.copyWith(fontSize: 19, height: 1.25)),
              ),
              // Belal 16.12.: "Events" führt zu allen Events, sonst steht hier,
              // dass es die aktuellen Top-Orte sind.
              if (_mood == LustBar.events)
                AllLink(label: 'Alle Events', onPressed: () => LoclRoutes.events(context))
              else if (entries.length > 1)
                Text('Top ${entries.length}', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
      ),
    );
    // Liquid Glass (Belal 18.12.): Zugeklappt schwebt das Blatt mit Rand und
    // runden Ecken über der Karte, hochgezogen wird es zur vollen Seite.
    return AnimatedBuilder(
      animation: _sheet,
      builder: (context, child) {
        final size = _sheet.isAttached ? _sheet.size : _peek;
        final t = ((size - _peek) / (_sheetMax - _peek)).clamp(0.0, 1.0);
        final side = 10 * (1 - t);
        final r = 30.0 - 4 * t;
        final rb = 44 * (1 - t);
        final radius = BorderRadius.only(
          topLeft: Radius.circular(r), topRight: Radius.circular(r),
          bottomLeft: Radius.circular(rb), bottomRight: Radius.circular(rb),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(side, 0, side, 8 * (1 - t)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [BoxShadow(color: const Color(0xFF111111).withValues(alpha: 0.16), blurRadius: 30, offset: const Offset(0, -6))],
            ),
            child: LiquidGlass(lite: true, milk: 0.86, borderRadius: radius, child: child!),
          ),
        );
      },
      child: ListView(
        controller: scroll,
        padding: EdgeInsets.only(bottom: tabBarSpace(context)),
        children: [
          TourTarget(
            id: 'today',
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              head,
              if (store.loading)
                Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    child: SkeletonBox(width: double.infinity, height: TodayCard.height(context), radius: 20))
              else if (entries.isEmpty && _mood == LustBar.events)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: EmptyCard(
                      title: 'Heute keine Events in deiner Nähe.',
                      action: 'Alle Events',
                      onAction: () => LoclRoutes.events(context)),
                )
              else if (entries.isEmpty && _mood != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: EmptyCard(
                      title: 'Gerade nichts für „$_mood“ in deiner Nähe.',
                      action: 'Alles zeigen',
                      onAction: () => setState(() => _mood = null)),
                )
              else if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: EmptyCard(
                      title: 'Gerade ruhig hier. Starte was, und ihr trefft euch draußen.',
                      action: 'Aktivität starten',
                      onAction: () => startMeetupAnywhere(context)),
                )
              else if (entries.length == 1)
                card(entries.first)
              else
                // Zugeklappt das Karussell, aufgeklappt die Liste darunter.
                ValueListenableBuilder<bool>(
                  valueListenable: _mapStill,
                  builder: (_, open, __) => open ? const SizedBox.shrink() : _carousel(entries, selected, live),
                ),
            ]),
          ),
          // Aufgeklappt: die ganze Liste in fester Reihenfolge, die gewählte
          // Karte mit Rahmen. Zugeklappt gar nicht da (Belal 15.12. abends):
          // sonst lugt die nächste Karte unter der Tab-Leiste hervor und man
          // scrollt nach unten, statt seitlich zu wischen.
          ValueListenableBuilder<bool>(
            valueListenable: _mapStill,
            builder: (_, open, child) => open || entries.length < 2 ? child! : const SizedBox.shrink(),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (entries.length > 1)
                for (final e in entries)
                  if (e.spot != null && e.spot!.id == selected) KeyedSubtree(key: _selKey, child: card(e)) else card(e),
              if (entries.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                  child: Center(
                    child: _mood == LustBar.events
                        ? AllLink(label: 'Alle Events', onPressed: () => LoclRoutes.events(context))
                        // Belal 17.12.: mit Filter direkt die Top 10 der Kategorie.
                        : (_moodCats?.isNotEmpty ?? false)
                            ? AllLink(
                                label: 'Alle Top 10 ansehen',
                                onPressed: () => LoclRoutes.cityList(context,
                                    title: 'Top 10 $_mood', category: _moodCats!.first, color: placeColors(_moodCats!.first).$2))
                            : AllLink(label: 'Mehr in Picks', onPressed: () => ShellScreen.goTo(context, ShellTab.discover)),
                  ),
                ),
              // Quellen (OSM, Fotos) stehen in Einstellungen > Quellen &
              // Bildnachweise (Belal 15.12.); das Google-Logo bleibt auf der Karte.
            ]),
          ),
        ],
      ),
    );
  }
}

/// "Bist du gerade hier?": automatisch, wenn man an einem Spot steht.
class _HereSheet extends StatelessWidget {
  const _HereSheet({required this.spot, required this.live});
  final LoclSpot spot;
  final LiveNow live;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final (bg, fg) = placeColors(spot.category);
    final photo = live.pins[spot.id]?.image ?? store.coverFor(spot);
    final friends = live.friends[spot.id] ?? const <LoclPerson>[];
    final people = placePeopleText(live, spot.id);
    final faces = placeFaces(live, spot.id);
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
        decoration: BoxDecoration(color: LoclColors.card, borderRadius: BorderRadius.circular(28)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: LoclColors.line, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 14),
          Row(children: [
            Container(
              width: 64,
              height: 64,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
              child: photo == null
                  ? DaleIcon(spotIcon(spot), color: fg, size: 28)
                  : NetImage(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => DaleIcon(spotIcon(spot), color: fg, size: 28)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('BIST DU GERADE HIER?',
                    style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: placeTextColor(spot.category), letterSpacing: 0.3)),
                const SizedBox(height: 2),
                Text(spot.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.title.copyWith(fontSize: 20)),
              ]),
            ),
          ]),
          if (faces.isNotEmpty && people != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              LoclAvatarStack(avatars: [for (final p in faces.take(4)) personAvatarOf(p, size: 24)], size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    friends.isNotEmpty
                        ? '${friends.first.firstName}${friends.length > 1 ? ' und ${friends.length - 1} weitere' : ''} ${friends.length > 1 ? 'sind' : 'ist'} auch da'
                        : people,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.ink)),
              ),
            ]),
          ],
          const SizedBox(height: 8),
          Text('Deine Freunde sehen 2 Stunden lang, dass du hier bist.', style: LoclType.meta.copyWith(fontSize: 12)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: () {
                    store.declineHere(spot.id);
                    Navigator.of(context).pop();
                  },
                  style: OutlinedButton.styleFrom(
                      foregroundColor: LoclColors.ink,
                      side: BorderSide(color: LoclColors.line),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  child: Text('Nein', style: LoclType.textStrong.copyWith(fontSize: 15)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    Navigator.of(context).pop();
                    try {
                      await store.checkInHere(spot);
                      HapticFeedback.mediumImpact();
                    } catch (e) {
                      messenger?.showSnackBar(SnackBar(content: Text(errorText(e))));
                    }
                  },
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF111111),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  child: Text('Ja, ich bin da', style: LoclType.textStrong.copyWith(fontSize: 15, color: Colors.white)),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

