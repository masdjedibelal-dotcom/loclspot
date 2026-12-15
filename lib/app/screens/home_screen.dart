import '../data/analytics.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/push.dart';
import '../data/quiet_picks.dart';
import '../data/start_areas.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import 'moment_viewer.dart' show momentHeroTag;
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/invite.dart';
import '../widgets/meetup_card.dart';
import '../widgets/coach.dart';
import '../widgets/home_parts.dart';
import '../widgets/map_frame.dart';
import '../widgets/quiet_parts.dart';
import '../widgets/spot_map.dart';
import 'lists_screen.dart' show EventTile, askFriendsForEvent, eventRowHeight;
import 'meetups_screen.dart';
import 'shell_screen.dart';

/// Home (Umbau "Aktivitäten zuerst", 13.12.): Wo ist was los, was kann ich
/// machen, mit wem. Feed: Deine Leute (Storys), Live-Ticker, "Was geht
/// gerade?" (Filterzeile, Kartenausschnitt mit denselben Pins, Orte) und
/// "Mach mit" (Aktivitäten). Karte: Vollbild, schwebendes Logo + Schalter.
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

class _HomeScreenState extends State<HomeScreen> {
  /// Ruhig-Modus nur beim Wechsel melden (Statistik).
  bool? _trackedQuiet;
  bool _feed = true;
  bool _tourAsked = false;
  // Für die Tour: leere App bekommt eine eigene Fassung (Belal 15.12.).
  bool _quietNow = false;
  HomeFilter _filter = HomeFilter.forYou;
  bool _newArea = false;
  String? _focus;

  /// Orte der Mini-Karte im Feed; die große Karte zeigt sie zuerst.
  // Belal 14.12.: die Orts-Karten unter der Mini-Karte (max 5) und der zuletzt
  // angetippte Ort, der auf der Mini-Karte markiert wird.
  List<String> _cardIds = const [];
  List<String> _homeIds = const [];
  String? _miniSel;

  /// Karussell wird gerade an die sichtbaren Pins angepasst (kein Wisch).
  bool _syncingPages = false;
  final _pages = PageController(viewportFraction: 0.8);
  // Belal 14.12.: Karussell unter der Mini-Karte rastet ein wie auf der großen Karte.
  final _miniPages = PageController(viewportFraction: 0.78);

  /// Spots, die gerade als Pin auf der Karte stehen (Reihenfolge der Karte).
  List<String>? _shown;
  final _scroll = ScrollController();
  int _actCount = 8;

  /// Umkreis des Jetzt-Feeds (km), änderbar im Abschnittskopf.
  double _radius = feedRadiusKm;
  bool _pushDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final store = context.store;
      store.ensureInfo(store.nearby.take(20).toList(), prefetch: true);
      // Wetter für Top Spots und "Passt gerade" (Belal 14.12.).
      unawaited(store.loadWeather());
      final prefs = await SharedPreferences.getInstance();
      final denied = await PushService.status() == 'denied' && !(prefs.getBool('push_banner_hidden') ?? false);
      if (!mounted) return;
      setState(() {
        // Belal 13.12.: Feed = jetzt und in der Nähe, keine Umkreis-Auswahl mehr.
        _radius = feedRadiusKm;
        _pushDenied = denied;
      });
      _loadReach();
    });
    _scroll.addListener(_maybeMore);
    _scroll.addListener(() {
      // Belal 14.12.: ab den Momenten ein kleiner fester Kopf (Ort + Momente).
      // Belal 15.12.: beim Umschalten hing es, weil jedes Mal das ganze Home
      // neu gebaut wurde. Jetzt merkt sich das nur der Kopf selbst.
      _stuck.value = _scroll.hasClients && _scroll.offset > 260;
    });
  }

  final _stuck = ValueNotifier<bool>(false);

  /// Kleiner fester Kopf beim Scrollen: links der Ort, rechts kleine Momente.
  /// Belal 15.12.: ohne eigene Momente und ohne bereits gesehene, als
  /// wischbare Reihe. Ohne Unschärfe (die kostete beim Einblenden Bilder).
  Widget _stickyHead(String? district, double top) {
    final store = context.store;
    final myId = store.me?.id;
    final ms = [
      for (final m in store.moments)
        if (m.author.id != myId && !store.isSeen(m.id)) m
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final spotIds = <String>[];
    final firsts = <LoclMoment>[];
    for (final m in ms) {
      if (spotIds.contains(m.spotId)) continue;
      spotIds.add(m.spotId);
      firsts.add(m);
    }
    final show = firsts.take(12).toList();
    final ids = spotIds.take(12).toList();
    final head = RepaintBoundary(
      child: Container(
        color: LoclColors.cream.withValues(alpha: 0.97),
        padding: EdgeInsets.fromLTRB(16, top + 6, 0, 8),
        child: SizedBox(
          height: 34,
          child: Row(children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: show.isEmpty ? double.infinity : 150),
              child: GestureDetector(
                onTap: () => _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const LiveDot(size: 8, gradient: true),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(district ?? 'deiner Nähe', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.heading.copyWith(fontSize: 17, height: 1.1)),
                  ),
                ]),
              ),
            ),
            if (show.isNotEmpty)
              Expanded(
                // Wischbar wie ein Karussell, rechtsbündig solange alles passt.
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  padding: const EdgeInsets.only(left: 10, right: 12),
                  itemCount: show.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, j) {
                    // reverse: j = 0 steht rechts. Neueste links, wie in der Reihe darunter.
                    final i = show.length - 1 - j;
                    final m = show[i];
                    return GestureDetector(
                      onTap: () => LoclRoutes.moments(context, ids, start: i),
                      child: Container(
                        width: 34,
                        height: 34,
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LoclColors.gradient),
                        child: Container(
                          padding: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(shape: BoxShape.circle, color: LoclColors.cream),
                          child: ClipOval(
                            child: m.mediaUrl != null && !m.isVideo
                                ? NetImage(m.mediaUrl!, width: 28, height: 28, fit: BoxFit.cover, errorBuilder: (_, __, ___) => personAvatarOf(m.author, size: 28))
                                : personAvatarOf(m.author, size: 28),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              )
            else
              const Spacer(),
          ]),
        ),
      ),
    );
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: ValueListenableBuilder<bool>(
        valueListenable: _stuck,
        // Der Kopf wird einmal gebaut und nur noch geschoben/eingeblendet.
        child: head,
        builder: (_, stuck, child) => IgnorePointer(
          ignoring: !stuck,
          child: AnimatedSlide(
            offset: stuck ? Offset.zero : const Offset(0, -0.3),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(opacity: stuck ? 1 : 0, duration: const Duration(milliseconds: 180), child: child),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _stuck.dispose();
    _pages.dispose();
    _miniPages.dispose();
    _scroll.dispose();
    homeMapOpen.value = false;
    super.dispose();
  }

  void _setFeed(bool f) {
    setState(() {
      _feed = f;
      if (!f) _mapOpened = true;
      if (!f && _filter == HomeFilter.myGroups) _filter = HomeFilter.forYou;
    });
    homeMapOpen.value = !f;
  }

  /// Infinite Scroll: kurz vor dem Ende die nächsten Aktivitäten.
  void _maybeMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 700) {
      final total = _acts(LiveNow.of(context.store)).length;
      if (_actCount < total) setState(() => _actCount += 8);
    }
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
  List<LoclSpot> _pool(LiveNow live) => context.store.located.where((s) => s.hasName && (live.showsUp(s) || !s.isVenue) && _spotOk(s, live)).toList();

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
  (List<LoclSpot>, String?, Set<String>) _places(LiveNow live, {Set<String> skip = const {}, bool quiet = false}) {
    double d(LoclSpot s) => s.distanceKm ?? 99;
    // Belal 15.12. (Build 76): bei wenig Leben unter "Gerade offen und gut"
    // nur die Top Spots der Umgebung (dieselbe Rangfolge wie in Entdecken),
    // die gerade offen sind und zur Tageszeit passen. Keine Kneipe am
    // Vormittag, nur weil dort ein Moment hängt, und keine Events.
    if (quiet) {
      final top = _quietTop10(skip, 1.6);
      final list = top.length >= 3 ? top : _quietTop10(skip, 3.75);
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
    final best = <String>{};
    // Belal 13.12.: immer 8-12 Orte. Fehlen welche, füllen die Top Spots auf.
    // Belal 14.12. abends: Mix aus jeder Kategorie (je die 1–2 besten), nur
    // was jetzt offen ist und noch mindestens 1 Std. offen bleibt, gewichtet
    // nach Tageszeit (um 22 Uhr kein Museum). Siehe quiet_picks.dart.
    if (list.length < 10 && (_filter == HomeFilter.forYou || _filter == HomeFilter.alone)) {
      final now = context.store.now;
      final n = 10 - list.length;
      final have = {for (final s in list) s.id};
      final reach = _radius < 1.6 ? 1.6 : _radius;
      var extra = quietTopSpots(pool.where((s) => d(s) <= reach), now, skip: have, max: n, weather: context.store.weather);
      // Zu wenig offen in Reichweite: bis 3 km schauen (aber nie Geschlossenes).
      if (extra.length < 5) extra = quietTopSpots(pool.where((s) => d(s) <= 3), now, skip: have, max: n, weather: context.store.weather);
      for (final s in extra) {
        best.add(s.id);
      }
      list = [...list, ...extra];
      if (list.length == best.length && list.isNotEmpty) note = 'Gerade ruhig, aber diese Spots haben offen.';
    }
    return (list.take(12).toList(), note, best);
  }

  /// Top Spots je Kategorie wie in Entdecken (store.cityList, ohne neue
  /// Google-Abfragen), dann gemischt nach Tageszeit, Wetter und "noch offen".
  /// Draußen zählt wie in Entdecken weiter (bis 5 km mit dem Rad).
  List<LoclSpot> _quietTop10(Set<String> skip, double km) {
    final store = context.store;
    final rank = <String, double>{};
    final pool = <LoclSpot>[];
    for (final cat in const ['cafe', 'food', 'bar', 'nightlife', 'culture', 'sport', 'outdoor']) {
      final l = store.cityList(cat, n: 12, maxKm: cat == 'outdoor' ? (km < 5 ? 5 : km) : km);
      for (var i = 0; i < l.length; i++) {
        if (skip.contains(l[i].id)) continue;
        rank.putIfAbsent(l[i].id, () => (12 - i).toDouble());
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

  /// Ticker: was gerade passiert (Freunde unterwegs, Aktivitäten, die bald
  /// starten, Events, volle Orte). Nur Echtes, keine erfundenen Zahlen.
  List<TickerItem> _ticker(LiveNow live) {
    final store = context.store;
    final now = store.now;
    final out = <(DateTime, TickerItem)>[];
    String ago(DateTime t) {
      final m = now.difference(t).inMinutes;
      // K3: kurz wie bei Instagram ("5 Min."), das "vor" steckt im Kontext.
      return m < 1
          ? 'jetzt'
          : m < 60
              ? '$m Min.'
              : '${m ~/ 60} Std.';
    }

    final seen = <String>{};
    final ms = [...store.moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final m in ms) {
      // Momente bis 6 Std. (vorher 2 Std.: dann stand oft nur ein Eintrag da).
      if (now.difference(m.createdAt).inMinutes > 360 || !seen.add(m.author.id)) continue;
      final s = store.spot(m.spotId);
      if (s == null || !s.hasName) continue;
      // K3: Profilbild + Spot + Zeit. Der Name steckt im Bild, das Verb fällt weg
      // (im Blatt "Gerade passiert" steht der Name davor).
      out.add((
        m.createdAt,
        TickerItem('${tickerVibe(s.category, now.hour)} · ${s.name}',
            name: m.author.firstName, nameInSheetOnly: true, person: m.author, ago: ago(m.createdAt), onTap: () => LoclRoutes.spot(context, s))
      ));
    }
    for (final m in store.feedMeetups) {
      final t = m.startsAt;
      if (t == null || m.isFull) continue;
      final mins = t.difference(now).inMinutes;
      if (mins < 0 || mins > 180) continue;
      // "Sonstiges" ist keine Aktivität: dann der Text der Aktivität.
      final what = m.activity == null || m.activity == 'Sonstiges'
          ? (m.note?.trim().isNotEmpty == true
              ? '\u201e${m.note!.trim().length > 28 ? '${m.note!.trim().substring(0, 26)}\u2026' : m.note!.trim()}\u201c'
              : 'was')
          : m.activity!;
      final at = whenText(t, now);
      out.add((
        now.subtract(Duration(minutes: (180 - mins) ~/ 2)),
        TickerItem('startet ${activityEmoji(what)} $what $at${m.spotsLeft != null && m.spotsLeft! <= 2 ? ' · nur noch ${m.spotsLeft} frei' : ''}',
            name: m.host.firstName, person: m.host, onTap: () => showMeetup(context, m))
      ));
    }
    for (final e in store.events) {
      if (!e.isLive(now)) continue;
      out.add((e.start, TickerItem('🎉 Läuft gerade: ${e.title}', icon: DaleIcons.event, onTap: () => LoclRoutes.event(context, e))));
    }
    for (final s in store.located) {
      final w = crowdWord(live.present(s.id), growing: live.growing(s.id));
      if (w != null && s.hasName) {
        out.add((
          now.subtract(const Duration(minutes: 30)),
          TickerItem('🔥 ${w.toLowerCase()}', name: s.name, image: store.coverFor(s), icon: categoryIcon(s.category), onTap: () => LoclRoutes.spot(context, s))
        ));
      }
    }
    out.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final x in out.take(12)) x.$2];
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

  Widget _sectionTitle(String t, {VoidCallback? onAll, String all = 'Alle'}) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 8, 8),
        child: Row(children: [
          Expanded(child: Text(t, style: LoclType.heading.copyWith(fontSize: 18))),
          if (onAll != null) AllLink(label: all, onPressed: onAll),
        ]),
      );

  /// Oben bei wenig Leben: "Plan mir den Tag" als schmale Zeile, dann Events.
  List<Widget> _quietTop(List<LoclEvent> shown, String title) {
    final store = context.store;
    final evSpots = [for (final e in shown) if (store.spot(e.spotId) case final sp?) sp];
    if (evSpots.any((sp) => store.coverFor(sp) == null || !sp.hasName)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        store.ensureInfo(evSpots);
        store.ensureCovers(evSpots);
      });
    }
    return [
      // Belal 14.12. abends: kleiner statt der großen schwarzen Karte.
      const Padding(padding: EdgeInsets.fromLTRB(14, 14, 14, 0), child: TourTarget(id: 'plan', child: PlanDayStrip())),
      if (shown.isNotEmpty) ...[
        _sectionTitle(title, onAll: () => LoclRoutes.events(context)),
        SizedBox(
          height: eventRowHeight(context),
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              for (final e in shown) Padding(padding: const EdgeInsets.only(right: 10), child: EventTile(event: e, onAsk: () => askFriendsForEvent(e, spot: store.spot(e.spotId)))),
            ],
          ),
        ),
      ],
      _sectionTitle('Gerade offen und gut', onAll: () => _setFeed(false), all: 'Karte'),
    ];
  }

  /// Unten bei wenig Leben: dale-Treffen, Aktivitäten (oder fertige Ideen),
  /// 2–3 dale-Listen, die gerade passen.
  List<Widget> _quietBottom(List<LoclMeetup> acts, {required List<ActivityIdea> ideas, String? district}) {
    final store = context.store;
    final now = store.now;
    final week = now.add(const Duration(days: 7));
    final dale = [
      for (final m in store.allMeetups)
        if (m.host.username == 'dale' && !m.isFull && m.startsAt != null && m.startsAt!.isAfter(now) && m.startsAt!.isBefore(week)) m
    ]..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
    final others = acts.where((m) => !dale.contains(m)).toList();
    final lists = quietLists(store.forYouLists.where((l) => l.owner.username == 'dale' && l.spotIds.length >= 3).toList(), now, district: district, weather: store.weather);
    void openAll() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MeetupsScreen()));
    return [
      if (dale.isNotEmpty) ...[
        _sectionTitle('Diese Woche mit dale'),
        MeetupRow(meetups: dale, padding: const EdgeInsets.symmetric(horizontal: 14)),
      ],
      _sectionTitle('Aktivitäten', onAll: openAll),
      if (others.isNotEmpty)
        MeetupRow(meetups: others, padding: const EdgeInsets.symmetric(horizontal: 14), onAll: openAll)
      else if (ideas.isNotEmpty)
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: ActivityIdeas(ideas: ideas))
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: EmptyCard(title: 'Noch keine Aktivität in deiner Nähe', action: 'Starte die erste', onAction: () => startMeetupAnywhere(context)),
        ),
      if (lists.isNotEmpty) ...[
        _sectionTitle('Passt gerade', onAll: () => ShellScreen.goTo(context, ShellTab.discover)),
        QuietListsRow(lists: lists),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = LiveNow.of(store);
    return Scaffold(
      backgroundColor: _feed ? LoclColors.cream : LoclColors.white,
      // Paket 1 (Belal 15.12.): Beim Umschalten wurde alles neu gebaut, die
      // Mini-Karte war kurz schwarz, Momente zeigten Symbole statt Fotos.
      // Jetzt bleiben Feed und Karte bestehen, die verdeckte Seite wird nur
      // nicht gezeichnet und pausiert. Die Karte entsteht beim ersten Öffnen.
      body: Stack(fit: StackFit.expand, children: [
        KeyedSubtree(key: const ValueKey('feed'), child: _hidden(!_feed, _buildFeed(live))),
        if (_mapOpened || !_feed) KeyedSubtree(key: const ValueKey('map'), child: _hidden(_feed, _buildMap(live))),
      ]),
    );
  }

  bool _mapOpened = false;

  Widget _hidden(bool hide, Widget child) => Offstage(offstage: hide, child: TickerMode(enabled: !hide, child: child));

  // ---------------------------------------------------------------- Kopf

  Widget _iconBadge({required IconData icon, required String label, required int count, required VoidCallback onTap, bool dotOnly = false}) =>
      Stack(clipBehavior: Clip.none, children: [
        RoundIconButton(icon: icon, label: label, onPressed: onTap),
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

  /// Wie viel gerade um dich los ist (Leute an Orten + frische Momente).
  static String vibeLine(int score) => score >= 12
      ? 'Ziemlich viel los hier in'
      : score >= 5
          ? 'Einiges los hier in'
          : score >= 1
              ? 'Bisschen was los hier in'
              : 'Gerade ruhig hier in';

  /// Kopf im Feed (Belal 14.12.: keine Bereichs-Überschriften, oben links nur,
  /// wie viel los ist und wo): Glocke, Postfach, Schalter.
  Widget _header(LiveNow live, String? district, {bool quiet = false}) {
    final store = context.store;
    var score = 0;
    for (final p in live.people.values) {
      score += p.length;
    }
    score += store.moments.where((m) => store.now.difference(m.createdAt).inMinutes < 60).length;
    // Belal 14.12.: Logo bleibt oben, darunter (vor dem Ticker) wie viel los ist und wo.
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        child: Row(children: [
          const DaleGlyph(size: 28),
          const SizedBox(width: 4),
          const Expanded(child: DaleWordmark(size: 26)),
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
          const SizedBox(width: 6),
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
          const SizedBox(width: 8),
          TourTarget(
            id: 'map',
            child: ViewSwitch(feed: _feed, onChanged: _setFeed),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
        child: Semantics(
          header: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(quiet ? 'Heute in' : vibeLine(score), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(district ?? 'deiner Nähe', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.heading.copyWith(fontSize: 24, height: 1.1)),
          ]),
        ),
      ),
    ]);
  }

  // ---------------------------------------------------------------- Karte

  /// Pin auf der Mini-Karte: Karussell fährt zur passenden Karte, sonst große Karte.
  void _miniPick(LoclSpot s) {
    final i = _cardIds.take(5).toList().indexOf(s.id);
    if (i < 0 || !_miniPages.hasClients) return _setFeed(false);
    setState(() => _miniSel = s.id);
    _miniPages.animateToPage(i, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  Widget _map(LiveNow live, {required bool mini, EdgeInsets padding = EdgeInsets.zero}) {
    final store = context.store;
    final now = store.now;
    return SpotMap(
      // Belal 14.12. abends: ruhige Orte nur, wenn sie noch mindestens 1 Std.
      // offen haben (um 22 Uhr kein Museum). Orte mit Leben bleiben immer.
      spots: _pool(live).where((s) => live.showsUp(s) || openFor(s, now)).toList(),
      pins: live.pins,
      // Belal 14.12.: Leucht-Flecken nur auf der großen Karte, die Mini-Karte bleibt ruhig.
      heat: store.heat,
      showHeat: !mini,
      bubbles: [
        if (!mini)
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
      focus: mini ? _miniSel : _focus,
      highlight: mini ? (_miniSel ?? _cardIds.firstOrNull) : (_focus ?? _shown?.firstOrNull),
      padding: padding,
      // Mini-Karte: die ersten 5 Orte; groß dieselben plus mehr (Belal 13.12.).
      maxPins: mini ? 5 : 14,
      // Belal 14.12.: Mini-Karte = die 5 Karten im Home, große Karte = alle Orte
      // aus dem Home zuerst, dann mehr.
      prefer: mini ? _cardIds : _homeIds,
      animate: !mini,
      // Paket 1: Mini-Karte zeigt im Ruhezustand ein Standbild.
      preview: mini,
      searchButton: !mini,
      onSpotTap: (s) => mini ? _miniPick(s) : _pickSpot(s),
      // Belal 14.12.: ist wenig los, stehen die besten Ziele der Gegend vorne
      // (Sterne mal Bewertungen, Bar/Café/Bühne vor Restaurant), nicht irgendwelche.
      rank: (s) => live.rank(s) + destinationScore(s) * 3,
      onAreaChanged: mini
          ? null
          : (la, ln) {
              _newArea = true;
              store.exploreArea(la, ln);
            },
      onLoadArea: mini
          ? null
          : (south, west, north, east) {
              _newArea = true;
              return store.loadBox(south, west, north, east);
            },
      onVisible: mini
          ? null
          : (v) {
              store.ensureInfo(v.where((s) => !s.hasName).toList());
              store.ensureCovers(v);
              // Karussell = genau die sichtbaren Pins.
              final reset = _newArea;
              _newArea = false;
              // Belal 14.12.: beim Zurückwischen sprang das Karussell immer ans
              // Ende, weil der gewählte Ort in der Pin-Liste nach hinten rutschte.
              // Jetzt bleibt die Reihenfolge stabil, neue Orte kommen hinten dran.
              final fresh = v.map((s) => s.id).toList();
              final prev = reset ? const <String>[] : (_shown ?? const <String>[]);
              // Nichts fällt raus (sonst verrutscht die Seite), erst "Hier schauen" setzt neu.
              final ids = [...prev, ...fresh.where((x) => !prev.contains(x))].take(24).toList();
              if (_shown?.join(',') == ids.join(',') && !reset) return;
              final lostFocus = _focus != null && !ids.contains(_focus);
              setState(() {
                _shown = ids;
                // Neue Gegend ("Hier schauen"): Karussell zurück auf den ersten Ort.
                if (reset || lostFocus) _focus = null;
              });
              if (!reset && !lostFocus) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_pages.hasClients) return;
                final i = _focus == null ? 0 : ids.indexOf(_focus!);
                if (i >= 0 && (_pages.page?.round() ?? 0) != i) {
                  // Nur das Karussell nachziehen, die Karte NICHT bewegen.
                  _syncingPages = true;
                  _pages.jumpToPage(i);
                  WidgetsBinding.instance.addPostFrameCallback((_) => _syncingPages = false);
                }
              });
            },
    );
  }

  /// Tipp auf Pin oder Karte (Entwurf): Pin hervorheben, Karussell
  /// nachziehen, halbes Blatt mit Andrang, Leuten und Aktivitäten.
  void _pickSpot(LoclSpot s) {
    setState(() => _focus = s.id);
    final i = (_shown ?? const <String>[]).indexOf(s.id);
    if (i >= 0 && _pages.hasClients && (_pages.page?.round() ?? 0) != i) {
      _syncingPages = true;
      _pages.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut).whenComplete(() => _syncingPages = false);
    }
    showPlaceSheet(context, s, onOpen: () => LoclRoutes.spot(context, s));
  }

  Widget _buildMap(LiveNow live) {
    final store = context.store;
    final top = MediaQuery.paddingOf(context).top;
    final shown = [
      for (final id in _shown ?? const <String>[])
        if (store.spot(id) case final s?) s
    ];
    final cards = shown.isNotEmpty ? shown : _places(live).$1;
    final ticker = _ticker(live);

    return Stack(children: [
      Positioned.fill(child: _map(live, mini: false, padding: EdgeInsets.only(top: top + 130, bottom: 240))),
      // Oben: schwebendes Logo + Schalter, darunter Filter und Ticker als Glas.
      Positioned(
        left: 0,
        right: 0,
        top: top + 6,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              // Belal 14.12.: Logo schwebt frei, ohne Glas-Hintergrund.
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 4, 12, 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [DaleGlyph(size: 24), SizedBox(width: 3), DaleWordmark(size: 22)]),
              ),
              const Spacer(),
              ViewSwitch(feed: false, onChanged: _setFeed),
            ]),
          ),
          // Belal 14.12.: Filter Für dich / Freunde / Heute entfernt.
          if (ticker.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 0), child: LiveTicker(items: ticker, glass: true)),
        ]),
      ),
      // Unten: Karussell der sichtbaren Orte, synchron mit den Pins.
      Positioned(
        left: 0,
        right: 0,
        bottom: tabBarSpace(context) - 26,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(children: [
              const Spacer(),
              RoundIconButton(icon: DaleIcons.near, label: 'Zu mir', glass: true, onPressed: () => setState(() => _focus = null)),
            ]),
          ),
          SizedBox(
            height: textScaled(context, 134),
            child: cards.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: EmptyCard(title: 'Gerade ruhig hier. Starte was, und ihr trefft euch draußen.', action: 'Aktivität starten', onAction: () => startMeetupAnywhere(context)),
                  )
                : PageView.builder(
                    controller: _pages,
                    padEnds: false,
                    itemCount: cards.length,
                    onPageChanged: (i) {
                      if (_syncingPages) return;
                      setState(() => _focus = cards[i].id);
                    },
                    itemBuilder: (_, i) => Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 14 : 5, right: 5),
                      child: PlaceCard(
                        spot: cards[i],
                        live: live,
                        width: double.infinity,
                        selected: cards[i].id == (_focus ?? cards.first.id),
                        onTap: () => _pickSpot(cards[i]),
                      ),
                    ),
                  ),
          ),
        ]),
      ),
    ]);
  }

  // ---------------------------------------------------------------- Feed

  /// "Lena und Jonas sind gerade im Englischen Garten · 600 m"
  Widget? _friendsLine(LiveNow live) {
    final store = context.store;
    String? best;
    for (final e in live.friends.entries) {
      if (best == null || e.value.length > live.friends[best]!.length) best = e.key;
    }
    if (best == null) return null;
    final s = store.spot(best);
    if (s == null || !s.hasName) return null;
    final fr = live.friends[best]!;
    final who = fr.length == 1
        ? '${fr[0].firstName} ist'
        : fr.length == 2
            ? '${fr[0].firstName} und ${fr[1].firstName} sind'
            : '${fr[0].firstName} und ${fr.length - 1} weitere sind';
    return Pressable(
      onTap: () => LoclRoutes.spot(context, s),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(children: [
          LoclAvatarStack(avatars: [for (final p in fr.take(3)) personAvatarOf(p, size: 26)], size: 26),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: who, style: LoclType.textStrong.copyWith(fontSize: 14)),
                TextSpan(text: ' gerade bei ${s.name}', style: LoclType.text.copyWith(fontSize: 14)),
                if (s.distanceText.isNotEmpty) TextSpan(text: ' · ${s.distanceText}', style: LoclType.meta.copyWith(fontSize: 13)),
              ]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildFeed(LiveNow live) {
    final store = context.store;
    final top = MediaQuery.paddingOf(context).top;
    final allActs = _acts(live);
    final acts = allActs.take(_actCount).toList();
    // Leere App (wenig Momente, Aktivitäten, Leute): Home zeigt, was man
    // heute trotzdem machen kann.
    final quiet = _isQuiet(live, allActs);
    _quietNow = quiet;
    if (quiet != _trackedQuiet && !store.loading) {
      _trackedQuiet = quiet;
      Analytics.capture('home_shown', {'quiet': quiet, 'activities': allActs.length});
    }
    final (qEvents, qTitle) = quiet ? _quietEvents() : (const <LoclEvent>[], '');
    final shownEvents = qEvents.take(10).toList();
    // Belal 14.12. abends: jedes Ding nur einmal. Was in "Heute los" steht,
    // kommt nicht noch mal ins Orts-Karussell.
    // Belal 15.12.: im ruhigen Home stehen Events schon oben; unter "Gerade
    // offen und gut" daher gar keine Event-Orte, nur gute offene Orte.
    final eventSpots = quiet ? {for (final e in store.events) e.spotId} : {for (final e in shownEvents) e.spotId};
    final (places, note, best) = _places(live, skip: eventSpots, quiet: quiet);
    // Leere Momente-Reihe und leere Aktivitäten: weitere offene Top Spots,
    // die nicht schon im Karussell stehen.
    final now = store.now;
    final taken = {...eventSpots, for (final s in places.take(6)) s.id};
    final near = _pool(live).where((s) => (s.distanceKm ?? 99) <= 3);
    final fillers = quietTopSpots(near, now, skip: taken, max: 6, weather: store.weather);
    final ideaSpots = quiet ? quietTopSpots(near, now, skip: {...taken, for (final s in fillers) s.id}, max: 8, weather: store.weather) : const <LoclSpot>[];
    final todayEvents = [
      for (final e in shownEvents)
        if (eventInRange(e, 'Heute', now))
          if (store.spot(e.spotId) case final sp? when sp.hasName) (e, sp)
    ];
    final ideas = quiet ? activityIdeas(ideaSpots, todayEvents, activityOf: activityForSpot) : const <ActivityIdea>[];
    // Namen und Titelbilder schon laden.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final near = store.located.where((s) => (s.distanceKm ?? 99) <= _radius && !s.hasName).take(12).toList();
      store.ensureInfo(near, prefetch: true);
      if (store.weather == null && !store.loading) unawaited(store.loadWeather());
    });
    final ticker = _ticker(live);
    final district = districtAt(store.lat, store.lng, nearbyCities: [
      for (final s in store.located)
        if ((s.distanceKm ?? 99) < 2 && s.info != null) s.info!.area
    ]);
    final friendsLine = _friendsLine(live);
    _cardIds = [for (final s in places.take(5)) s.id];
    _homeIds = [for (final s in places) s.id];
    if (_feed) _maybeAskHere(live);
    // Einführung einmal nach dem ersten Login, wenn alles geladen ist.
    if (!store.loading && !_tourAsked) {
      _tourAsked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          Tour.maybeStart(context,
              ready: () => mounted && _feed && !context.store.loading && (context.findAncestorStateOfType<ShellScreenState>()?.tab ?? 0) == 0,
              quiet: () => _quietNow);
      });
    }
    // Belal 14.12.: beim Scrollen nichts unter Uhrzeit und Akku – fester
    // Streifen in Hintergrundfarbe hinter der Statusleiste.
    return Stack(children: [
      RefreshIndicator(
        color: LoclColors.pink,
        onRefresh: () {
          unawaited(store.loadWeather());
          return store.refreshNearby();
        },
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.only(top: top, bottom: tabBarSpace(context)),
          children: [
            _header(live, district, quiet: quiet),
            // Bis die erste Ladung komplett ist (Orte, Namen, Titelbilder,
            // Momente, Aktivitäten): Skeleton statt springender Zwischenstände.
            if (store.loading) ...[
              const _FeedSkeleton(),
            ] else ...[
              if (_pushDenied)
                _PushBanner(onClose: () async {
                  setState(() => _pushDenied = false);
                  (await SharedPreferences.getInstance()).setBool('push_banner_hidden', true);
                }),
              // Belal 13.12.: Ticker über den Storys; Storys heißen "Momente"
              // (Freunde und Orte).
              if (ticker.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 0), child: LiveTicker(items: ticker)),
              const SizedBox(height: 12),
              _PeopleStories(live: live, fillers: fillers),
              if (quiet) ..._quietTop(shownEvents, qTitle),
              // Belal 14.12.: keine Überschriften ("Momente", "Wo ist was los?"),
              // Ort steht oben im Kopf.
              const SizedBox(height: 8),
              if (friendsLine != null) friendsLine,
              if (note != null && !quiet)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                  child: Text(note, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
                ),
              // Kartenausschnitt mit denselben Pins. Tipp öffnet die Karte.
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                child: Semantics(
                  button: true,
                  label: 'Karte öffnen',
                  child: GestureDetector(
                    onTap: () => _setFeed(false),
                    child: RoundedMapFrame(
                      radius: 22,
                      background: LoclColors.cream,
                      child: SizedBox(
                        height: 230,
                        child: Stack(children: [
                          // Belal 14.12.: beim schnellen Hochscrollen hing es kurz, weil die
                          // Karte (Plattform-Ansicht) neu erzeugt wurde. Jetzt bleibt sie bestehen.
                          Positioned.fill(child: _KeepMapAlive(child: RepaintBoundary(child: IgnorePointer(child: _map(live, mini: true))))),
                          Positioned(
                            right: 10,
                            top: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: LoclColors.pureWhite, borderRadius: BorderRadius.circular(14)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.open_in_full_rounded, size: 14, color: Color(0xFF111111)),
                                const SizedBox(width: 4),
                                Text('Karte', style: LoclType.meta.copyWith(fontWeight: FontWeight.w800, color: const Color(0xFF111111))),
                              ]),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              if (places.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                  child: _filter == HomeFilter.forYou
                      ? EmptyCard(title: 'Gerade ruhig hier. Starte was, und ihr trefft euch draußen.', action: 'Aktivität starten', onAction: () => startMeetupAnywhere(context))
                      : EmptyCard(title: 'Gerade nichts in diesem Filter', action: 'Alles zeigen', onAction: () => setState(() => _filter = HomeFilter.forYou)),
                )
              else
                SizedBox(
                  height: textScaled(context, 156),
                  child: Builder(builder: (_) {
                    final shown = places.take(5).toList();
                    final more = places.length > 5;
                    return PageView.builder(
                      controller: _miniPages,
                      padEnds: false,
                      itemCount: shown.length + (more ? 1 : 0),
                      onPageChanged: (i) {
                        HapticFeedback.selectionClick();
                        setState(() => _miniSel = i < shown.length ? shown[i].id : null);
                      },
                      itemBuilder: (_, i) {
                        final pad = EdgeInsets.only(left: i == 0 ? 14 : 5, right: 5, top: 12);
                        if (i >= shown.length) {
                          // Belal 14.12.: hinten "Mehr sehen" → große Karte. Keine Karte,
                          // nur Kreis-Icon mit Text darunter wie "Posten" bei den Momenten.
                          return Padding(
                            padding: pad,
                            child: MoreTile(
                              icon: DaleIcons.map,
                              label: 'Mehr sehen',
                              sub: '+${places.length - 5} auf der Karte',
                              semantics: 'Mehr auf der Karte sehen',
                              onTap: () {
                                _focus = _miniSel;
                                _setFeed(false);
                              },
                            ),
                          );
                        }
                        final s = shown[i];
                        return Padding(
                          padding: pad,
                          child: PlaceCard(
                            spot: s,
                            live: live,
                            width: double.infinity,
                            nameLines: 2,
                            selected: s.id == (_miniSel ?? shown.first.id),
                            reason: best.contains(s.id) ? 'Beliebt' : null,
                            onStart: best.contains(s.id) ? () => startMeetup(context, s) : null,
                            onTap: () {
                              setState(() => _miniSel = s.id);
                              showPlaceSheet(context, s, onOpen: () => LoclRoutes.spot(context, s));
                            },
                          ),
                        );
                      },
                    );
                  }),
                ),
              if (quiet) ..._quietBottom(allActs, ideas: ideas, district: district) else ...[
              // ------------------------------------------------- Mach mit
              // Belal 14.12.: keine Überschrift, nur "Alle"; Starten gibt es erst dort.
              // Belal 14.12.: kleine Zeile "Aktivitäten" links, "Alle" rechts.
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 8, 6),
                child: Row(children: [
                  Expanded(child: Text('Aktivitäten', style: LoclType.heading.copyWith(fontSize: 18))),
                  AllLink(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MeetupsScreen()))),
                ]),
              ),
              if (acts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: EmptyCard(
                    title: 'Gerade keine Aktivitäten in deiner Nähe',
                    action: 'Alle Aktivitäten',
                    onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MeetupsScreen())),
                  ),
                )
              else
                // Belal 14.12.: überall dieselbe Wischreihe, höchstens 5, dann "Alle".
                MeetupRow(
                    meetups: allActs,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    onAll: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MeetupsScreen()))),
              ],
              const Padding(padding: EdgeInsets.fromLTRB(18, 14, 18, 0), child: GoogleAttribution(osm: true)),
            ],
          ],
        ),
      ),
      Positioned(left: 0, right: 0, top: 0, height: top, child: ColoredBox(color: LoclColors.cream)),
      _stickyHead(district, top),
    ]);
  }
}

class _StoryAutoplay extends StatefulWidget {
  const _StoryAutoplay({required this.urls, this.delay = 0});
  final List<String> urls;
  final int delay;

  @override
  State<_StoryAutoplay> createState() => _StoryAutoplayState();
}

class _StoryAutoplayState extends State<_StoryAutoplay> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (!HomeScreen.autoplay) return;
    _t = Timer(Duration(milliseconds: 600 * (widget.delay % 5)), () {
      if (!mounted) return;
      _t = Timer.periodic(const Duration(milliseconds: 3200), (_) => _next());
    });
  }

  /// Belal 14.12.: beim Wechsel schimmerten Symbole durch. Jetzt wird das
  /// nächste Bild erst geladen, das alte bleibt deckend darunter liegen.
  Future<void> _next() async {
    if (!mounted || widget.urls.length < 2 || isCovered(context)) return;
    final url = widget.urls[(_i + 1) % widget.urls.length];
    try {
      await precacheImage(NetImage.provider(url), context);
    } catch (_) {
      return;
    }
    if (mounted) setState(() => _i++);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Widget _img(int i) {
    final url = widget.urls[i % widget.urls.length];
    return NetImage(url, key: ValueKey('$url$i'), fit: BoxFit.cover, shimmer: i == 0, errorBuilder: (_, __, ___) => const SizedBox());
  }

  @override
  Widget build(BuildContext context) {
    if (!HomeScreen.autoplay) return _img(0);
    // Wie eine Postkarte: das neue Bild gleitet von der Seite herein,
    // zoomt sanft heran und wandert dann langsam weiter (abwechselnd links/rechts).
    final dir = _i.isEven ? 1.0 : -1.0;
    return ClipRect(
      child: Stack(fit: StackFit.expand, children: [
        if (_i > 0) _Drift(dir: -dir, start: 1, child: _img(_i - 1)),
        TweenAnimationBuilder<double>(
          key: ValueKey(_i),
          tween: Tween(begin: _i == 0 ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          builder: (_, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(offset: Offset(dir * 18 * (1 - v), 0), child: child),
          ),
          child: _Drift(dir: dir, start: 0, child: _img(_i)),
        ),
      ]),
    );
  }
}

/// Langsamer Zoom mit seitlichem Wandern (Ken Burns).
class _Drift extends StatelessWidget {
  const _Drift({required this.dir, required this.start, required this.child});
  final double dir;
  final double start;
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: start, end: 1),
        duration: const Duration(milliseconds: 3800),
        builder: (_, v, c) => Transform.translate(
          offset: Offset(dir * 6 * v, 0),
          child: Transform.scale(scale: 1.12 - 0.06 * v, child: c),
        ),
        child: SizedBox.expand(child: child),
      );
}

/// "Dein Moment": letztes eigenes Bild mit pinkem Ring, unten rechts am
/// eigenen Profilbild ein kleines Plus zum Weiterposten.
class _MyMomentTile extends StatelessWidget {
  const _MyMomentTile({required this.mine, required this.width, required this.height});
  final List<LoclMoment> mine; // neueste zuerst
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final last = mine.first;
    final sp = store.spot(last.spotId);
    final (bg, fg) = placeColors(sp?.category ?? 'other');
    final img = mine.map((m) => m.isVideo ? null : m.mediaUrl).firstWhere((u) => u != null, orElse: () => null) ?? (sp == null ? null : store.coverFor(sp));
    final spotIds = <String>[];
    for (final m in mine.reversed) {
      if (!spotIds.contains(m.spotId)) spotIds.add(m.spotId);
    }
    final me = store.me;
    final n = mine.length;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(clipBehavior: Clip.none, children: [
        Semantics(
          button: true,
          label: n == 1 ? 'Dein Moment ansehen' : 'Deine $n Momente ansehen',
          excludeSemantics: true,
          child: Pressable(
            onTap: () => LoclRoutes.moments(context, spotIds, authorId: store.userId),
            child: Container(
              width: width,
              height: height,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(gradient: LoclColors.gradient, borderRadius: BorderRadius.circular(20)),
              child: Container(
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(17.5)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(fit: StackFit.expand, children: [
                    Container(color: bg, alignment: Alignment.center, child: DaleIcon(categoryIcon(sp?.category ?? 'other'), color: fg, size: 40)),
                    if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00000000), Color(0x00000000), Color(0xA8000000)],
                            stops: [0, 0.45, 1]),
                      ),
                    ),
                    Positioned(
                      left: 7,
                      right: 3,
                      bottom: 8,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Dein Moment',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 12, color: Colors.white)),
                        Text(n == 1 ? last.agoText(store.now) : '$n · ${last.agoText(store.now)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: LoclType.meta.copyWith(fontSize: 11, color: Colors.white.withValues(alpha: 0.9))),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        // Eigenes Profilbild mit kleinem Plus: eigener Tipp-Bereich zum Posten.
        Positioned(
          left: 8,
          top: 8,
          child: Semantics(
            button: true,
            label: 'Neuen Moment posten',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => LoclRoutes.camera(context),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Stack(clipBehavior: Clip.none, children: [
                  if (me != null)
                    Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: personAvatarOf(me, size: 30),
                    ),
                  Positioned(
                    left: me == null ? 0 : 20,
                    top: me == null ? 0 : 20,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      child: const Icon(Icons.add_rounded, size: 14, color: Colors.white),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _PeopleStories extends StatelessWidget {
  const _PeopleStories({required this.live, this.fillers = const []});
  final LiveNow live;

  /// Offene Top Spots für die leere Reihe ("Sei der Erste hier").
  final List<LoclSpot> fillers;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final ms = [...store.moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final byAuthor = <String, LoclMoment>{};
    for (final m in ms) {
      if (m.author.id == store.userId) continue;
      byAuthor.putIfAbsent(m.author.id, () => m);
    }
    final friends = byAuthor.values.where((m) => store.following.contains(m.author.id)).toList();
    // Fremde Menschen zeigen wir nicht als Person, sondern als Spot in der
    // Nähe, an dem gerade gepostet wurde (ein Kreis pro Spot).
    final friendSpots = {for (final m in friends) m.spotId};
    final othersBySpot = <String, List<LoclMoment>>{};
    for (final m in ms) {
      if (m.author.id == store.userId || store.following.contains(m.author.id) || friendSpots.contains(m.spotId)) continue;
      othersBySpot.putIfAbsent(m.spotId, () => []).add(m);
    }
    // Wie bei Storys üblich: Ungesehenes vorne, Gesehenes grau hinten.
    bool personSeen(LoclMoment m) => ms.where((x) => x.author.id == m.author.id).every((x) => store.isSeen(x.id));
    bool spotSeenOthers(String spotId) => othersBySpot[spotId]!.every((x) => store.isSeen(x.id));
    friends.sort((a, b) => (personSeen(a) ? 1 : 0).compareTo(personSeen(b) ? 1 : 0));
    // Story-Reihe: erst Menschen (Du, Freunde), rechts daneben die Spots mit
    // Live-Fenster (Momente von anderen). Ungesehenes vorne, sonst Ranking.
    final others = [for (final l in othersBySpot.values) l.first]..sort((a, b) {
        final seen = (spotSeenOthers(a.spotId) ? 1 : 0).compareTo(spotSeenOthers(b.spotId) ? 1 : 0);
        if (seen != 0) return seen;
        final sa = store.spot(a.spotId), sb = store.spot(b.spotId);
        return (sb == null ? 0 : live.rank(sb)).compareTo(sa == null ? 0 : live.rank(sa));
      });
    final order = [...friends, ...others];
    final spotOrder = <String>[];
    for (final m in order) {
      if (!spotOrder.contains(m.spotId)) spotOrder.add(m.spotId);
    }

    void invite() => inviteToDale(context);

    // Eigene Momente (Belal 14.12.): vorne als "Dein Moment" wie bei Insta
    // "Deine Story". Tipp öffnet die eigenen Momente, das Plus postet neu.
    final mine = [for (final m in ms) if (m.author.id == store.userId) m];

    // Hohe Story-Kacheln wie im Entwurf (Belal 13.12.).
    const cw = 104.0, ch = 156.0;
    final me = TourTarget(
      id: 'post',
      child: mine.isNotEmpty ? _MyMomentTile(mine: mine, width: cw, height: ch) : Semantics(
        button: true,
        label: 'Moment posten',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => LoclRoutes.camera(context),
          child: CustomPaint(
            painter: _DashedRect(color: const Color(0xFFBBBBBB), radius: 18),
            child: SizedBox(
              width: cw - 14,
              height: ch,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                // Belal 14.12.: klar als Kamera-Knopf, ohne eigenes Profilbild.
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: LoclColors.ink, shape: BoxShape.circle),
                  child: Icon(Icons.photo_camera_rounded, size: 24, color: LoclColors.white),
                ),
                const SizedBox(height: 8),
                Text('Posten', style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      ),
    );

    Widget card(
        {required LoclMoment m,
        List<String> more = const [],
        required bool seen,
        required Color ring,
        required Widget badge,
        required String title,
        required String sub,
        required String label}) {
      final sp = store.spot(m.spotId);
      final img = (!m.isVideo ? m.mediaUrl : null) ?? (sp == null ? null : store.coverFor(sp));
      final (bg, fg) = placeColors(sp?.category ?? 'other');
      return Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: () => LoclRoutes.moments(context, spotOrder, start: spotOrder.indexOf(m.spotId)),
          child: Opacity(
            opacity: seen ? 0.75 : 1,
            child: Container(
              width: cw,
              height: ch,
              padding: EdgeInsets.all(seen ? 0 : 2.5),
              decoration: BoxDecoration(color: seen ? Colors.transparent : ring, borderRadius: BorderRadius.circular(20)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(seen ? 20 : 17.5),
                child: Stack(fit: StackFit.expand, children: [
                  // Belal 14.12.: Kachel wächst beim Antippen ins Vollbild (Hero).
                  Hero(
                    tag: momentHeroTag(m.spotId),
                    child: Stack(fit: StackFit.expand, children: [
                      Container(color: bg, alignment: Alignment.center, child: DaleIcon(categoryIcon(sp?.category ?? 'other'), color: fg, size: 40)),
                      // Belal 13.12.: Storys laufen schon im Feed (Bilder blenden
                      // durch, leichter Zoom), ohne dass man reintippen muss.
                      // Belal 14.12.: gesehen = kein Autoplay mehr, nur das letzte Bild, ausgegraut.
                      if (img != null && seen)
                        ColorFiltered(
                          colorFilter: const ColorFilter.matrix([
                            0.2126, 0.7152, 0.0722, 0, 0, //
                            0.2126, 0.7152, 0.0722, 0, 0,
                            0.2126, 0.7152, 0.0722, 0, 0,
                            0, 0, 0, 1, 0,
                          ]),
                          child: NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                        )
                      else if (img != null)
                        _StoryAutoplay(urls: [img, ...more.where((u) => u != img)], delay: spotOrder.indexOf(m.spotId)),
                    ]),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x00000000), Color(0xA8000000)],
                          stops: [0, 0.45, 1]),
                    ),
                  ),
                  Positioned(left: 8, top: 8, child: badge),
                  Positioned(
                    left: 9,
                    right: 8,
                    bottom: 8,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white)),
                      Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LoclType.meta.copyWith(fontSize: 11, color: Colors.white.withValues(alpha: 0.9))),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    if (order.isEmpty && fillers.isNotEmpty) {
      // Belal 14.12. abends: leere Reihe kleiner und ruhiger. Vorne Posten
      // (oder eigene Momente), daneben offene Top Spots "Sei der Erste hier".
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: QuietMomentsRow(
          lead: TourTarget(
            id: 'post',
            child: mine.isNotEmpty
                ? _MyMomentTile(mine: mine, width: QuietMomentsRow.w, height: QuietMomentsRow.h)
                : QuietPostTile(onTap: () => LoclRoutes.camera(context), painter: _DashedRect(color: const Color(0xFFBBBBBB), radius: 16)),
          ),
          spots: fillers,
        ),
      );
    }

    if (order.isEmpty) {
      // Niemand hat in der Nähe gepostet: nur "Du" und ein Satz.
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
        child: Row(children: [
          me,
          const SizedBox(width: 12),
          Expanded(child: EmptyLine(mine.isEmpty ? 'Gerade keine Momente in deiner Nähe' : 'Sonst gerade keine Momente in deiner Nähe', icon: DaleIcons.camera)),
        ]),
      );
    }

    Widget tile(LoclMoment m, bool friend) {
      final sp = store.spot(m.spotId);
      return card(
        m: m,
        more: [
          for (final x in ms)
            if (x.author.id == m.author.id && !x.isVideo && x.mediaUrl != null) x.mediaUrl!
        ],
        seen: personSeen(m),
        ring: LoclColors.pink,
        badge: personAvatarOf(m.author, size: 30, ring: true),
        title: m.author.firstName,
        sub: [if (sp?.hasName == true) sp!.name, m.agoText(store.now)].join(' · '),
        label: '${m.author.firstName}, ${sp?.name ?? ''}',
      );
    }

    Widget spotTile(LoclMoment m, int n) {
      final sp = store.spot(m.spotId);
      final (bg, fg) = placeColors(sp?.category ?? 'other');
      final cover = sp == null ? null : store.coverFor(sp);
      if (sp != null && cover == null) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers([sp]));
      return card(
        m: m,
        more: [
          for (final x in othersBySpot[m.spotId]!)
            if (!x.isVideo && x.mediaUrl != null) x.mediaUrl!
        ],
        seen: spotSeenOthers(m.spotId),
        ring: LoclColors.pink, // ungesehen = dale-Pink (Belal 13.12.)
        // Belal 13.12.: wie bei Personen ein rundes Profilbild, hier das
        // Titelfoto des Orts (Symbol nur, solange es lädt).
        badge: Container(
          width: 30,
          height: 30,
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LoclColors.gradient),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
            child: cover == null
                ? DaleIcon(categoryIcon(sp?.category ?? 'other'), size: 14, color: fg)
                : NetImage(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => DaleIcon(categoryIcon(sp?.category ?? 'other'), size: 14, color: fg)),
          ),
        ),
        title: sp?.hasName == true ? sp!.name : (sp != null && sp.categoryLabel.isNotEmpty ? sp.categoryLabel : 'In der Nähe'),
        sub: n == 1 ? m.agoText(store.now) : plural(n, 'Moment', 'Momente'),
        label: '${sp?.name ?? 'Spot'}, $n neue Momente',
      );
    }

    return SizedBox(
      height: ch + 10,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        children: [
          me,
          const SizedBox(width: 6),
          for (final m in friends) Padding(padding: const EdgeInsets.only(right: 6), child: tile(m, true)),
          if (friends.isNotEmpty && others.isNotEmpty)
            Container(width: 1, height: ch - 30, margin: const EdgeInsets.fromLTRB(4, 15, 10, 15), color: LoclColors.line),
          for (final m in others) Padding(padding: const EdgeInsets.only(right: 6), child: spotTile(m, othersBySpot[m.spotId]!.length)),
          if (friends.isEmpty)
            Semantics(
              button: true,
              label: 'Freunde einladen',
              excludeSemantics: true,
              child: Pressable(
                onTap: invite,
                child: SizedBox(
                  width: 70,
                  height: ch,
                  // Belal 14.12.: mittig zu den Moment-Kacheln.
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: LoclColors.line, width: 2)),
                      child: Icon(Icons.person_add_alt_rounded, color: LoclColors.ink),
                    ),
                    const SizedBox(height: 5),
                    Text('Einladen', style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LoadingRow extends StatefulWidget {
  const _LoadingRow();
  @override
  State<_LoadingRow> createState() => _LoadingRowState();
}

class _LoadingRowState extends State<_LoadingRow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.45).animate(_c),
        child: Container(
          height: 80,
          decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(24)),
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Container(width: 64, height: 64, decoration: BoxDecoration(color: LoclColors.line, borderRadius: BorderRadius.circular(14))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                FractionallySizedBox(
                    widthFactor: 0.6, child: Container(height: 12, decoration: BoxDecoration(color: LoclColors.line, borderRadius: BorderRadius.circular(6)))),
                const SizedBox(height: 8),
                FractionallySizedBox(
                    widthFactor: 0.8, child: Container(height: 10, decoration: BoxDecoration(color: LoclColors.line, borderRadius: BorderRadius.circular(5)))),
              ]),
            ),
          ]),
        ),
      );
}

/// Ladezustand des Feeds (Belal 13.12.): Skeleton mit Schimmer in genau
/// der Form der echten Abschnitte, damit beim Laden nichts umspringt.
class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget title(double w) => Padding(padding: const EdgeInsets.fromLTRB(18, 22, 18, 12), child: SkeletonBox(width: w, height: 22, radius: 8));
    Widget row(double h, List<double> widths, {double r = 18}) => SizedBox(
          height: h,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [for (final w in widths) Padding(padding: const EdgeInsets.only(right: 10), child: SkeletonBox(width: w, height: h, radius: r))],
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      title(130),
      row(156, const [90, 90, 90, 90, 90], r: 20),
      const Padding(padding: EdgeInsets.fromLTRB(14, 12, 14, 0), child: SkeletonBox(height: 44, radius: 22)),
      title(170),
      row(38, const [96, 86, 86, 70], r: 19),
      const Padding(padding: EdgeInsets.fromLTRB(14, 12, 14, 0), child: SkeletonBox(height: 230, radius: 22)),
      const SizedBox(height: 12),
      SizedBox(
        height: 122,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.only(right: 10), child: _PlaceCardSkeleton())],
        ),
      ),
      title(110),
      for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.fromLTRB(14, 0, 14, 12), child: SkeletonBox(height: 200, radius: 22)),
    ]);
  }
}

/// Platzhalter in Form einer Ort-Karte: Bild links, drei Zeilen rechts.
class _PlaceCardSkeleton extends StatelessWidget {
  const _PlaceCardSkeleton();
  @override
  Widget build(BuildContext context) => Container(
        width: 270,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: LoclColors.card, borderRadius: BorderRadius.circular(18)),
        child: const Row(children: [
          SkeletonBox(width: 76, height: 76, radius: 16),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              SkeletonBox(width: 70, height: 10, radius: 5),
              SizedBox(height: 8),
              SkeletonBox(width: 130, height: 16, radius: 6),
              SizedBox(height: 8),
              SkeletonBox(width: 100, height: 10, radius: 5),
              SizedBox(height: 10),
              SkeletonBox(width: 90, height: 20, radius: 10),
            ]),
          ),
        ]),
      );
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
                  ? DaleIcon(categoryIcon(spot.category), color: fg, size: 28)
                  : NetImage(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => DaleIcon(categoryIcon(spot.category), color: fg, size: 28)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('BIST DU GERADE HIER?', style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: placeTextColor(spot.category), letterSpacing: 0.3)),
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

/// Hinweis, wenn Mitteilungen abgelehnt wurden: ohne sie verpasst man Zusagen.
class _PushBanner extends StatelessWidget {
  const _PushBanner({required this.onClose});
  final VoidCallback onClose;

  // K5: eine Zeile mit Glocke + Schalter (wie iOS). Wegwischen blendet aus.
  @override
  Widget build(BuildContext context) => Dismissible(
        key: const ValueKey('push-banner'),
        onDismissed: (_) => onClose(),
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
          decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            const DaleIcon(DaleIcons.bell, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text('Mitteilungen', style: LoclType.textStrong)),
            Switch.adaptive(value: false, onChanged: (_) => PushService.openSettings()),
          ]),
        ),
      );
}

/// Gestrichelter Rahmen (Posten-Kachel in der Story-Reihe).
class _DashedRect extends CustomPainter {
  _DashedRect({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, d + 7), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRect old) => old.color != color;
}

/// Hält die Mini-Karte im Feed am Leben, auch wenn sie aus dem Bild scrollt.
class _KeepMapAlive extends StatefulWidget {
  const _KeepMapAlive({required this.child});
  final Widget child;
  @override
  State<_KeepMapAlive> createState() => _KeepMapAliveState();
}

class _KeepMapAliveState extends State<_KeepMapAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
