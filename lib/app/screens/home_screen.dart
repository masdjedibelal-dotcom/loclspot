import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/push.dart';
import '../data/start_areas.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import '../widgets/spot_map.dart';
import 'meetups_screen.dart';
import 'shell_screen.dart';

/// Home: „Was ist jetzt um dich los“. Roter Faden: alles hängt am Spot.
/// Zwei Ansichten per Umschalter oben: die lebendige Karte (Spot-Pins mit
/// Moment-Bild, Freunden und Andrang, Heatmap, Ticker, Wischkarten nach
/// Zeitfenster) und der Feed (Storys von Menschen, Wer kommt mit?, Spots mit
/// dem meisten Leben, lädt beim Scrollen nach).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Filter auf der Karte. Der zweite Wert ist der interne Schlüssel.
/// Benannt nach dem, was man dort macht. "Freunde" ist ein eigener Schalter davor.
const homeFilters = <(String, String?)>[
  ('Alles', null),
  ('Essen & Trinken', 'eat'),
  ('Ausgehen', 'out'),
  ('Draußen', 'outdoor'),
  // Aktivitäten stehen schon oben in der Reihe, hier nur Events.
  ('Events', 'events'),
];

class _HomeScreenState extends State<HomeScreen> {
  bool _feed = true;
  String? _filter;

  /// Nur Spots, an denen gerade Freunde sind (unabhängig von der Kategorie).
  bool _friendsOnly = false;
  String? _focus;
  /// Karussell wird gerade an die sichtbaren Pins angepasst (kein Wisch).
  bool _syncingPages = false;
  final _pages = PageController(viewportFraction: 0.82);

  /// Spots, die gerade als Pin auf der Karte stehen (Reihenfolge der Karte).
  List<String>? _shown;
  final _scroll = ScrollController();
  int _feedCount = 10;

  /// Umkreis des Jetzt-Feeds (km), änderbar im Abschnittskopf.
  double _radius = feedRadiusKm;
  bool _pushDenied = false;
  bool _explain = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final store = context.store;
      store.ensureInfo(store.nearby.take(30).toList());
      final prefs = await SharedPreferences.getInstance();
      final denied = await PushService.status() == 'denied' && !(prefs.getBool('push_banner_hidden') ?? false);
      if (!mounted) return;
      setState(() {
        _radius = prefs.getDouble('feed_radius_km') ?? feedRadiusKm;
        // Alte Werte (1/1,5/3/5 km) auf die neue Erreichbarkeit abbilden.
        if (!reachOptions.any((r) => r.$1 == _radius)) _radius = _radius <= 1 ? 0.8 : _radius <= 3 ? 1.6 : 12;
        _explain = !(prefs.getBool('explain_seen') ?? false);
        _pushDenied = denied;
      });
      _loadReach();
    });
    _scroll.addListener(_maybeMore);
  }

  @override
  void dispose() {
    _pages.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Infinite Scroll: kurz vor dem Ende die nächsten 10 Spots.
  void _maybeMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 700) {
      final total = _feedSpots(LiveNow(context.store)).length;
      if (_feedCount < total) setState(() => _feedCount += 10);
    }
  }

  /// Spots, zu denen wir schon gefragt haben ("Bist du gerade hier?").
  final Set<String> _hereAsked = {};

  /// Der Spot, an dem ich gerade bin (unter 80 m), falls noch nicht gefragt.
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

  Set<String?> _meetupSpots() => {for (final m in context.store.meetups) m.spotId};
  Set<String> _eventSpots() {
    final store = context.store;
    return {
      for (final e in store.events)
        if (e.isLive(store.now) || store.eventsOn(store.now).contains(e)) e.spotId,
    };
  }

  /// Gleicher Filter für Karte und Feed.
  bool Function(LoclSpot) _matcher(String? f, LiveNow live) {
    final meetups = f == 'meetups' || f == 'plans' ? _meetupSpots() : const <String?>{};
    final events = f == 'events' || f == 'plans' ? _eventSpots() : const <String>{};
    return (s) => _matches(s, f, live, meetups, events);
  }

  bool _matches(LoclSpot s, String? f, LiveNow live, Set<String?> meetups, Set<String> events) {
    if (_friendsOnly && !live.friends.containsKey(s.id)) return false;
    if (f == null) return true;
    if (f == 'friends') return live.friends.containsKey(s.id);
    if (f == 'meetups') return meetups.contains(s.id);
    if (f == 'events') return events.contains(s.id);
    if (f == 'plans') return meetups.contains(s.id) || events.contains(s.id);
    if (f == 'eat') return const {'cafe', 'food', 'bakery'}.contains(s.category);
    // Ausgehen = Bars und Nachtleben. Museen, Kirchen, Sehenswürdigkeiten gehören nicht dazu.
    if (f == 'out') return const {'bar', 'nightlife'}.contains(s.category) && !s.isVenue;
    if (f == 'culture') return s.category == 'culture' && !s.isVenue;
    return s.category == f;
  }

  /// Die Filter-Chips (nur die, zu denen es gerade etwas gibt).
  Widget _filterChips(LiveNow live, {bool floating = true}) {
    final meetupSpots = _meetupSpots();
    final eventSpots = _eventSpots();
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          // Freunde: eigener Schalter mit Avataren, getrennt von den Tätigkeiten.
          if (live.friends.isNotEmpty) ...[
            _FriendsToggle(
              on: _friendsOnly,
              friends: {for (final l in live.friends.values) ...l}.take(3).toList(),
              onTap: () => setState(() {
                _friendsOnly = !_friendsOnly;
                _feedCount = 10;
              }),
            ),
            Container(width: 1, height: 22, margin: const EdgeInsets.fromLTRB(4, 9, 12, 9), color: LoclColors.line),
          ],
          for (final (label, key) in homeFilters)
            if ((key != 'friends' || live.friends.isNotEmpty) &&
                (key != 'meetups' || meetupSpots.any((id) => id != null)) &&
                (key != 'events' || eventSpots.isNotEmpty) &&
                (key != 'plans' || eventSpots.isNotEmpty || meetupSpots.any((id) => id != null)) &&
                // Leere Filter gar nicht zeigen.
                (key == null || key == _filter || key == 'plans' || _hasAny(key, live)))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: floating
                    ? _FloatChip(label: label, selected: _filter == key, onTap: () => setState(() => _filter = key))
                    : LoclChip(
                        label: label,
                        height: 34,
                        selected: _filter == key,
                        onTap: () => setState(() {
                              _filter = key;
                              _feedCount = 10;
                            })),
              ),
        ],
      ),
    );
  }

  bool _hasAny(String key, LiveNow live) {
    final ok = _matcher(key, live);
    return context.store.located.any((s) => (s.distanceKm ?? 99) <= 5 && ok(s));
  }


  Future<void> _pickRadius(BuildContext b) async {
    final v = await showGlassMenu<double>(b, [
      for (final r in reachOptions)
        GlassMenuItem(r.$1, r.$3 == 'walk' ? Icons.directions_walk_rounded : Icons.directions_car_rounded, r.$2, selected: reachLabel(_radius) == r.$2),
    ]);
    if (v == null || !mounted) return;
    setState(() {
      _radius = v;
      _feedCount = 10;
    });
    (await SharedPreferences.getInstance()).setDouble('feed_radius_km', v);
    _loadReach();
  }

  /// EINE Regel für Feed und Karte: welche Spots überhaupt in Frage kommen
  /// (Filter, Name bekannt, keine Kinos ohne Grund). Der Feed nimmt davon die
  /// in Reichweite, die Karte die im Ausschnitt. Beide nach [LiveNow.rank].
  List<LoclSpot> _pool(LiveNow live) {
    final ok = _matcher(_filter, live);
    return context.store.located
        .where((s) => s.hasName && !s.isBlocked && s.category != 'other')
        // Freunde-Schalter: nur Spots, an denen gerade Freunde sind.
        .where((s) => !_friendsOnly || (live.friends[s.id]?.isNotEmpty ?? false))
        .where((s) => _filter != null ? ok(s) : (live.showsUp(s) || !s.isVenue))
        .toList();
  }

  /// Größere Reichweite (Auto): Spots bis dorthin aus der Datenbank holen und
  /// für die nächsten Kandidaten Name/Bewertung laden.
  Future<void> _loadReach() async {
    final store = context.store;
    if (_radius > 2) await store.loadArea(_radius);
    if (!mounted) return;
    final cand = store.located.where((s) => s.info == null && (s.distanceKm ?? 99) <= _radius).toList()
      ..sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
    await store.ensureInfo(cand.take(60).toList());
  }

  List<LoclSpot> _feedSpots(LiveNow live) {
    final store = context.store;
    List<LoclSpot> list;
    if (_filter == 'meetups' || _filter == 'events' || _filter == 'plans') {
      // Direkt aus den Aktivitäten/Events, auch wenn der Spot nicht im Umkreis geladen ist.
      final ids = {
        if (_filter != 'events') ..._meetupSpots().whereType<String>(),
        if (_filter != 'meetups') ..._eventSpots(),
      };
      list = [
        for (final id in ids)
          if (store.spot(id) case final s?) s
      ];
    } else {
      // Fester Umkreis (ca. 20 Min. zu Fuß). Ohne Filter nur Spots mit echtem
      // Grund; ruhige Spots stehen in Ideen.
      // "Alles": erst Spots mit Grund (Freunde, Leute, Momente, Events), danach
      // gute Orte im Umkreis. Nur Freunde gibt es über den Freunde-Schalter.
      list = _pool(live)
          .where((s) => (s.distanceKm ?? 99) <= _radius || (live.friends[s.id]?.isNotEmpty ?? false))
          .toList();
    }
    // Dieselbe Reihenfolge wie auf der Karte: das gemeinsame Ranking.
    list.sort((a, b) => live.rank(b).compareTo(live.rank(a)));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = LiveNow(store);
    return Scaffold(
      backgroundColor: _feed ? LoclColors.cream : LoclColors.white,
      body: _feed ? _buildFeed(live) : _buildMap(live),
    );
  }

  // ---------------------------------------------------------------- Kopf

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        child: Row(children: [
          const DaleGlyph(size: 28),
          const SizedBox(width: 4),
          const Expanded(child: DaleWordmark(size: 26)),
          _ViewToggle(feed: _feed, onChanged: (f) => setState(() => _feed = f)),
          const SizedBox(width: 8),
          Stack(clipBehavior: Clip.none, children: [
            RoundIconButton(
              icon: Icons.mail_outline_rounded,
              label: 'Nachrichten und Aktivität',
              glass: !_feed,
              onPressed: () async {
                if (!await ensureSignedIn(context, reason: 'Melde dich an, um Nachrichten zu sehen.')) return;
                if (mounted) LoclRoutes.inbox(context);
              },
            ),
            // Punkt, wenn es neue Aktivität gibt (Follower, Zusagen, Reaktionen).
            if (context.store.newActivity > 0)
              Positioned(
                right: 2,
                top: 2,
                child: IgnorePointer(
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2)),
                  ),
                ),
              ),
          ]),
        ]),
      );

  // ---------------------------------------------------------------- Karte

  Widget _buildMap(LiveNow live) {
    final store = context.store;
    final spots = _pool(live);
    final items = _nowItems(live);
    final top = MediaQuery.paddingOf(context).top;

    return Stack(children: [
      Positioned.fill(
        child: SpotMap(
          spots: spots,
          pins: live.pins,
          heat: store.heat,
          // Aktivitäten ohne festen Ort als pulsierende Blase in ihrer Gegend.
          bubbles: [
            for (final m in store.meetups)
              if (m.spotId == null && m.areaLat != null && m.areaLng != null && (_filter == null || _filter == 'events'))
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
            if (_filter == null)
              for (final f in store.friendLocations)
                if (!store.moments.any((m) => m.author.id == f.person.id && store.now.difference(m.createdAt).inMinutes < 120)) f,
          ],
          onFriendTap: (p) => LoclRoutes.person(context, p),
          center: (store.lat, store.lng),
          me: store.me,
          myPosition: store.hasLocation ? (store.lat, store.lng) : null,
          focus: _focus,
          highlight: _focus ?? items.firstOrNull?.spot?.id,
          padding: EdgeInsets.only(top: top + 160, bottom: 250),
          maxPins: 12,
          searchButton: true,
          onSpotTap: (s) => LoclRoutes.spot(context, s),
          rank: live.rank,
          onAreaChanged: (la, ln) => store.exploreArea(la, ln),
          onVisible: (v) {
            store.ensureInfo(v.where((s) => !s.hasName).toList());
            store.ensureCovers(v);
            // Karussell = genau die sichtbaren Pins.
            final ids = v.map((s) => s.id).toList();
            if (_shown?.join(',') == ids.join(',')) return;
            setState(() {
              _shown = ids;
              if (_focus != null && !ids.contains(_focus)) _focus = null;
            });
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || !_pages.hasClients) return;
              final list = _nowItems(LiveNow(store));
              final i = _focus == null ? 0 : list.indexWhere((x) => x.spot?.id == _focus);
              if (i >= 0 && (_pages.page?.round() ?? 0) != i) {
                // Nur das Karussell nachziehen, die Karte NICHT bewegen
                // (sonst springt sie beim Verschieben zurück).
                _syncingPages = true;
                _pages.jumpToPage(i);
                WidgetsBinding.instance.addPostFrameCallback((_) => _syncingPages = false);
              }
            });
          },
        ),
      ),
      // Oben: Kopf, Live-Ticker, Filter
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        // Weicher Verlauf hinter Kopf, Ticker und Filtern: die Karte läuft
        // darunter aus, nichts liegt unruhig hinter den Chips.
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [LoclColors.white, LoclColors.white.withValues(alpha: 0.92), LoclColors.white.withValues(alpha: 0)],
              stops: const [0, 0.72, 1],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.only(top: top, bottom: 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _header(),
              const SizedBox(height: 6),
              _filterChips(live),
            ]),
          ),
        ),
      ),
      // Unten: Zeitfenster und Wischkarten, synchron mit der Karte
      Positioned(
        left: 0,
        right: 0,
        bottom: tabBarSpace(context) - 6,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(children: [
              const Spacer(),
              RoundIconButton(
                icon: Icons.near_me_rounded,
                label: 'Zu mir',
                glass: true,
                onPressed: () => setState(() => _focus = null),
              ),
            ]),
          ),
          SizedBox(
            height: 112,
            child: items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: _NowCard(
                        item: _NowItem(
                            kind: 'Gerade ist hier nichts los',
                            title: 'Ideen für später',
                            sub: 'Poste einen Moment, damit andere sehen, was los ist',
                            onTap: () => LoclRoutes.camera(context))),
                  )
                : PageView.builder(
                    controller: _pages,
                    padEnds: false,
                    itemCount: items.length,
                    onPageChanged: (i) {
                      if (_syncingPages) return;
                      setState(() => _focus = items[i].spot?.id);
                    },
                    itemBuilder: (_, i) => Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 14 : 5, right: 5),
                      child: _NowCard(item: items[i]),
                    ),
                  ),
          ),
        ]),
      ),
    ]);
  }

  /// Wischkarten je Zeitfenster: Treffen, Events und Spots mit Leben.
  /// Wischkarten unter der Karte: nur Spots (was gerade los ist), mit
  /// Freunden als kleine Avatare und der Zahl der Leute vor Ort.
  List<_NowItem> _nowItems(LiveNow live) {
    final store = context.store;
    final shown = _shown;
    var spots = shown != null && shown.isNotEmpty
        ? shown.map(store.spot).whereType<LoclSpot>().toList()
        : (store.located.where((s) => s.hasName && (live.count(s.id) > 0 || live.friends.containsKey(s.id))).toList()
          ..sort((a, b) => live.rank(b).compareTo(live.rank(a))));
    if (spots.isEmpty) {
      spots = store.located.where((s) => s.hasName && !s.isVenue).toList()..sort((a, b) => live.rank(b).compareTo(live.rank(a)));
    }
    return [
      for (final s in spots.take(12))
        _NowItem(
          kind: live.badge[s.id] ?? s.categoryLabel,
          title: s.hasName ? s.name : 'Lädt …',
          sub: s.distanceText,
          spot: s,
          image: live.photo[s.id] ?? store.coverFor(s),
          friends: [
            ...?live.friends[s.id],
            ...?live.people[s.id]?.where((p) => !(live.friends[s.id]?.any((f) => f.id == p.id) ?? false)),
          ],
          count: live.count(s.id),
          onTap: () => LoclRoutes.spot(context, s),
        ),
    ];
  }

  // ---------------------------------------------------------------- Feed

  Widget _buildFeed(LiveNow live) {
    final store = context.store;
    final top = MediaQuery.paddingOf(context).top;
    final all = _feedSpots(live);
    final shown = all.take(_feedCount).toList();
    // Namen und Titelbilder für die nächste Seite schon laden.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final next = all.take(_feedCount + 10).toList();
      store.ensureInfo(next.where((s) => !s.hasName).toList());
      store.ensureCovers(next);
    });
    final now = store.now;
    // Events: laufend oder in den nächsten 7 Tagen, eigene Reihe.
    final upcomingEvents = [
      for (final e in store.events)
        if (e.isLive(now) || (e.start.isAfter(now) && e.start.difference(now).inDays < 7)) e
    ]..sort((a, b) => live.rankEvent(b).compareTo(live.rankEvent(a)));
    // Aktivitäten: nur Aktivitäten, volle (ohne mich) nicht mehr vorne.
    final acts = [
      for (final m in store.meetups)
        if (!m.isFull || store.joinedMeetup(m)) m
    ]..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    // Deine Pläne: selbst gestartet oder zugesagt, dazu Events mit Zusage.
    final plans = <Object>[
      for (final m in store.allMeetups)
        if (store.joinedMeetup(m) && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 3))))) m,
      for (final e in store.events)
        if (store.isGoing(e.id) && (e.isLive(now) || e.start.isAfter(now))) e,
    ]..sort((a, b) {
        DateTime t(Object x) => x is LoclMeetup ? (x.startsAt ?? now.add(const Duration(days: 30))) : (x as LoclEvent).start;
        return t(a).compareTo(t(b));
      });
    return RefreshIndicator(
      color: LoclColors.pink,
      onRefresh: () => store.refreshNearby(),
      child: ListView(
        controller: _scroll,
        padding: EdgeInsets.only(top: top, bottom: tabBarSpace(context)),
        children: [
          _header(),
          if (store.loading && store.located.isEmpty) ...[
            const _FeedSkeleton(),
          ] else ...[
            if (_explain)
              _ExplainCard(onDone: () async {
                setState(() => _explain = false);
                (await SharedPreferences.getInstance()).setBool('explain_seen', true);
              }),
            if (_pushDenied)
              _PushBanner(onClose: () async {
                setState(() => _pushDenied = false);
                (await SharedPreferences.getInstance()).setBool('push_banner_hidden', true);
              }),
            if (_hereSpot() case final here?) _HereCard(spot: here, onDone: () => setState(() => _hereAsked.add(here.id))),
            _PeopleStories(live: live),
            if (plans.isNotEmpty) ...[
              _SectionTitle(title: 'Deine Pläne'),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [for (final x in plans) Padding(padding: const EdgeInsets.only(right: 8), child: _PlanPill(item: x))],
                ),
              ),
            ],
            _SectionTitle(
              title: 'Aktivitäten',
              action: 'Alle',
              onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MeetupsScreen())),
            ),
            if (acts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: EmptyCard(
                  title: 'Gerade keine Aktivitäten in deiner Nähe',
                  action: 'Aktivität starten',
                  onAction: () => startMeetupAnywhere(context),
                ),
              )
            else
              SizedBox(
                height: textScaled(context, 240),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final m in acts.take(10))
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Align(alignment: Alignment.topLeft, child: MeetupMini(meetup: m)),
                      ),
                  ],
                ),
              ),
            if (upcomingEvents.isNotEmpty) ...[
              _SectionTitle(title: 'Events', action: 'Alle', onAction: () => LoclRoutes.events(context)),
              SizedBox(
                height: textScaled(context, 236),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final e in upcomingEvents.take(10))
                      Padding(padding: const EdgeInsets.only(right: 10), child: Align(alignment: Alignment.topLeft, child: _EventMini(event: e))),
                  ],
                ),
              ),
            ],
            Builder(
              builder: (b) => _SectionTitle(
                title: switch (districtAt(store.lat, store.lng, nearbyCities: [
                  for (final s in store.located)
                    if ((s.distanceKm ?? 99) < 2 && s.info != null) s.info!.area
                ])) {
                  final d? => 'Jetzt bei dir in $d',
                  null => 'Jetzt bei dir',
                },
                action: '${reachLabel(_radius)} ▾',
                onAction: () => _pickRadius(b),
              ),
            ),
            Padding(padding: const EdgeInsets.only(bottom: 10), child: _filterChips(live, floating: false)),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: _filter == null
                    ? EmptyCard(
                        title: 'Gerade nichts in ${reachLabel(_radius)}',
                        action: 'Ideen ansehen',
                        onAction: () => ShellScreen.goTo(context, ShellTab.discover),
                      )
                    : EmptyCard(
                        title: 'Gerade nichts in diesem Filter',
                        action: 'Alles zeigen',
                        onAction: () => setState(() => _filter = null),
                      ),
              ),
            for (final s in shown) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12), child: _LiveSpotCard(spot: s, live: live)),
            if (shown.length < all.length)
              const Padding(padding: EdgeInsets.fromLTRB(14, 0, 14, 12), child: _LoadingRow())
            else ...[
              if (shown.isNotEmpty && _filter == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                  child: Row(children: [
                    Icon(Icons.check_circle_rounded, size: 18, color: LoclColors.mint),
                    const SizedBox(width: 6),
                    Expanded(child: Text('Du bist auf dem neuesten Stand.', style: LoclType.meta.copyWith(fontSize: 14))),
                    TextButton(
                      onPressed: () => ShellScreen.goTo(context, ShellTab.discover),
                      child: Text('Ideen für später', style: LoclType.textStrong.copyWith(fontSize: 14)),
                    ),
                  ]),
                ),
              const Padding(padding: EdgeInsets.fromLTRB(18, 4, 18, 0), child: GoogleAttribution()),
            ],
          ],
        ],
      ),
    );
  }
}

// ==================================================================== Teile

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.feed, required this.onChanged});
  final bool feed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, IconData icon, bool active, bool value) => Semantics(
          button: true,
          selected: active,
          label: label,
          excludeSemantics: true,
          child: Pressable(
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: active ? LoclColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(19)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: active ? LoclColors.white : LoclColors.grey),
                const SizedBox(width: 5),
                Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: active ? LoclColors.white : LoclColors.grey)),
              ]),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: LoclColors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x1F111111), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        seg('Feed', Icons.view_agenda_outlined, feed, true),
        seg('Karte', Icons.map_outlined, !feed, false),
      ]),
    );
  }
}

class _FloatChip extends StatelessWidget {
  const _FloatChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? LoclColors.ink : LoclColors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? LoclColors.ink : LoclColors.line),
            ),
            child: Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: selected ? LoclColors.white : LoclColors.ink)),
          ),
        ),
      );
}

class _NowItem {
  _NowItem({required this.kind, required this.title, required this.sub, required this.onTap, this.spot, this.image, this.friends = const [], this.count = 0});
  final String kind;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final LoclSpot? spot;
  final String? image;
  final List<LoclPerson> friends;
  final int count;
}

class _NowCard extends StatelessWidget {
  const _NowCard({required this.item});
  final _NowItem item;

  @override
  Widget build(BuildContext context) {
    final s = item.spot;
    return SoftCard(
      padding: const EdgeInsets.all(10),
      onTap: item.onTap,
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 84,
            height: 84,
            child: item.image != null
                ? NetImage(item.image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SpotFallback(s))
                : Container(color: spotTileColor, child: s == null ? null : Icon(categoryIcon(s.category), color: LoclColors.grey, size: 30)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.kind.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LoclType.meta.copyWith(fontSize: 10.5, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: LoclColors.pink)),
            const SizedBox(height: 2),
            Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 16)),
            const SizedBox(height: 6),
            Row(children: [
              if (item.friends.isNotEmpty) ...[
                SizedBox(
                  width: 20.0 + 16.0 * (item.friends.take(3).length - 1) + 4,
                  height: 24,
                  child: Stack(children: [
                    for (var k = 0; k < item.friends.take(3).length; k++) Positioned(left: 16.0 * k, child: personAvatarOf(item.friends[k], size: 24)),
                  ]),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  item.friends.isNotEmpty
                      ? '${item.count > item.friends.length ? item.count : item.friends.length} gerade da${item.sub.isNotEmpty ? ' · ${item.sub}' : ''}'
                      : item.count > 0
                          ? '${item.count} gerade da${item.sub.isNotEmpty ? ' · ${item.sub}' : ''}'
                          : item.sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LoclType.meta.copyWith(fontWeight: FontWeight.w700, color: LoclColors.ink),
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 10, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: LoclType.heading.copyWith(fontSize: 20))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!, style: LoclType.textStrong.copyWith(color: LoclColors.ink, fontSize: 14))),
        ]),
      );
}

/// Storys oben im Feed: nur Menschen. Du (posten), dann Freunde mit Ort,
/// dann andere in der Nähe. Leer: Hinweis zum Posten und Einladen.
class _PeopleStories extends StatelessWidget {
  const _PeopleStories({required this.live});
  final LiveNow live;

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

    void invite() => SharePlus.instance.share(ShareParams(
          text: 'Ich bin auf dale. Da siehst du, was gerade um dich los ist, und gehst einfach hin.\nhttps://apps.apple.com/app/id6845815702',
          subject: 'Komm zu dale',
        ));

    final me = Semantics(
      button: true,
      label: 'Moment posten',
      excludeSemantics: true,
      child: Pressable(
        onTap: () => LoclRoutes.camera(context),
        child: SizedBox(
          width: 70,
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              store.me != null
                  ? personAvatarOf(store.me!, size: 62)
                  : Container(width: 62, height: 62, decoration: BoxDecoration(color: LoclColors.lilac, shape: BoxShape.circle)),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: LoclColors.ink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2)),
                  child: Icon(Icons.add_rounded, size: 16, color: LoclColors.white),
                ),
              ),
            ]),
            const SizedBox(height: 5),
            Text('Du', style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );

    if (order.isEmpty) {
      // Niemand hat in der Nähe gepostet: nur "Du" und ein Satz.
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
        child: Row(children: [
          me,
          const SizedBox(width: 12),
          const Expanded(child: EmptyLine('Gerade keine Momente in deiner Nähe', icon: Icons.photo_camera_outlined)),
        ]),
      );
    }

    Widget tile(LoclMoment m, bool friend) {
      final s = store.spot(m.spotId);
      return Semantics(
        button: true,
        label: '${m.author.firstName}, ${s?.name ?? ''}',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => LoclRoutes.moments(context, spotOrder, start: spotOrder.indexOf(m.spotId)),
          child: SizedBox(
            width: 70,
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: personSeen(m) ? LoclColors.line : (friend ? LoclColors.pink : LoclColors.ink), width: personSeen(m) ? 1.5 : 3)),
                child: Opacity(opacity: personSeen(m) ? 0.55 : 1, child: personAvatarOf(m.author, size: 54)),
              ),
              const SizedBox(height: 5),
              Text(m.author.firstName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
              Text(s?.hasName == true ? s!.name : m.agoText(store.now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LoclType.meta.copyWith(fontSize: 10, color: friend ? LoclColors.pink : LoclColors.grey, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
    }

    Widget spotTile(LoclMoment m, int n) {
      final s = store.spot(m.spotId);
      final img = (!m.isVideo ? m.mediaUrl : null) ?? (s == null ? null : store.coverFor(s));
      return Semantics(
        button: true,
        label: '${s?.name ?? 'Spot'}, $n neue Momente',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => LoclRoutes.moments(context, spotOrder, start: spotOrder.indexOf(m.spotId)),
          child: SizedBox(
            width: 70,
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: spotSeenOthers(m.spotId) ? LoclColors.line : LoclColors.ink, width: spotSeenOthers(m.spotId) ? 1.5 : 2.5)),
                foregroundDecoration:
                    spotSeenOthers(m.spotId) ? BoxDecoration(color: LoclColors.white.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(20)) : null,
                child: Container(
                  width: 54,
                  height: 54,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: spotTileColor, borderRadius: BorderRadius.circular(16)),
                  child: img == null
                      ? Icon(Icons.place_rounded, color: LoclColors.ink)
                      : NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                ),
              ),
              const SizedBox(height: 5),
              Text(s?.hasName == true ? s!.name : 'In der Nähe',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
              Text(n == 1 ? m.agoText(store.now) : plural(n, 'Moment', 'Momente'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
    }

    return SizedBox(
      height: 122,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        children: [
          me,
          const SizedBox(width: 6),
          for (final m in friends) Padding(padding: const EdgeInsets.only(right: 6), child: tile(m, true)),
          if (friends.isNotEmpty && others.isNotEmpty) Container(width: 1, height: 62, margin: const EdgeInsets.fromLTRB(4, 4, 10, 0), color: LoclColors.line),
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
                  child: Column(children: [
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

class _EventMini extends StatelessWidget {
  const _EventMini({required this.event});
  final LoclEvent event;

  static const _days = ['MO', 'DI', 'MI', 'DO', 'FR', 'SA', 'SO'];

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.spot(event.spotId);
    final now = store.now;
    final img = event.imageUrl ?? (s == null ? null : store.coverFor(s));
    final liveNow = event.isLive(now);
    return SizedBox(
      width: 200,
      child: GestureDetector(
        onTap: () => LoclRoutes.event(context, event),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          // Bild oben, Datum als Block links oben (wie ein Kalenderblatt).
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 150,
              width: 200,
              child: Stack(fit: StackFit.expand, children: [
                if (img != null)
                  NetImage(img, fit: BoxFit.cover)
                else
                  Container(color: spotTileColor, child: Icon(Icons.event_outlined, size: 34, color: LoclColors.grey)),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    width: 44,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(color: LoclColors.pureWhite, borderRadius: BorderRadius.circular(10)),
                    child: Column(children: [
                      Text(liveNow ? 'JETZT' : _days[event.start.weekday - 1],
                          style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, color: liveNow ? LoclColors.pink : const Color(0xFF111111))),
                      Text(liveNow ? hm(event.start) : '${event.start.day}',
                          style: LoclType.heading.copyWith(fontSize: liveNow ? 13 : 18, height: 1.1, color: const Color(0xFF111111))),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text(event.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
          Text(
            [hm(event.start), if (s != null && s.hasName) s.name, if (s != null) s.distanceText].where((e) => e.isNotEmpty).join(' · '),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta,
          ),
        ]),
      ),
    );
  }
}

/// Ein Plan als kleine Pille: Aktivität oder Event mit Zeit.
class _PlanPill extends StatelessWidget {
  const _PlanPill({required this.item});
  final Object item;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final x = item;
    final String label;
    final IconData icon;
    if (x is LoclMeetup) {
      label = '${x.activity ?? 'Aktivität'} · ${meetupWhen(x, store.now)}';
      icon = x.activity == null ? Icons.groups_outlined : activityIcon(x.activity!);
    } else {
      final e = x as LoclEvent;
      label = '${e.title} · ${e.isLive(store.now) ? 'Jetzt' : '${_EventMini._days[e.start.weekday - 1][0]}${_EventMini._days[e.start.weekday - 1][1].toLowerCase()} ${hm(e.start)}'}';
      icon = Icons.event_outlined;
    }
    return Material(
      color: LoclColors.cream,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => x is LoclMeetup ? showMeetup(context, x) : LoclRoutes.event(context, x as LoclEvent),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: LoclColors.ink),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 13)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Spot-Karte im Feed: Live-Momente, Andrang, Freunde dort.
class _LiveSpotCard extends StatelessWidget {
  const _LiveSpotCard({required this.spot, required this.live});
  final LoclSpot spot;
  final LiveNow live;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final moments = [...(store.momentsBySpot[spot.id] ?? const <LoclMoment>[])]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    // Jedes Bild nur einmal (auch nicht zusätzlich als Titelbild).
    final allPhotos = moments.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl!).toSet().toList();
    final cover = store.coverFor(spot);
    final count = live.count(spot.id);
    final fr = live.friends[spot.id] ?? const <LoclPerson>[];

    Widget tile(String? url, double h, {int more = 0}) => ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: h,
            color: spotTileColor,
            alignment: Alignment.center,
            child: Stack(fit: StackFit.expand, children: [
              if (url != null)
                NetImage(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
              else
                Center(child: Text(spot.moodWord, style: LoclType.heading.copyWith(color: LoclColors.grey))),
              if (more > 0)
                Container(
                  color: Colors.black.withValues(alpha: 0.45),
                  alignment: Alignment.center,
                  child: Text('+$more', style: LoclType.heading.copyWith(color: Colors.white, fontSize: 22)),
                ),
            ]),
          ),
        );

    // 1 Bild groß · 2 nebeneinander · ab 3 Bento (groß links, zwei klein rechts, letztes mit +N).
    final images = allPhotos.isNotEmpty ? allPhotos : [cover];
    const h = 180.0;
    final Widget grid = switch (images.length) {
      1 => tile(images[0], h),
      2 => Row(children: [Expanded(child: tile(images[0], h)), const SizedBox(width: 4), Expanded(child: tile(images[1], h))]),
      _ => Row(children: [
          Expanded(flex: 3, child: tile(images[0], h)),
          const SizedBox(width: 4),
          Expanded(
            flex: 2,
            child: Column(children: [
              tile(images[1], (h - 4) / 2),
              const SizedBox(height: 4),
              tile(images[2], (h - 4) / 2, more: images.length - 3),
            ]),
          ),
        ]),
    };
    return SoftCard(
      padding: const EdgeInsets.all(8),
      radius: 24,
      onTap: () => LoclRoutes.spot(context, spot),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onTap: moments.isEmpty ? null : () => LoclRoutes.moments(context, [spot.id]),
          child: Stack(children: [
            grid,
            Positioned(
              left: 8,
              top: 8,
              child: Row(children: [
                if (count > 0) _Pill(dot: true, text: '$count gerade da'),
              ]),
            ),
            if (moments.isNotEmpty)
              Positioned(
                right: 8,
                top: 8,
                child: _Pill(text: moments.length == 1 ? '1 Moment heute' : '${moments.length} Momente heute', dark: true),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(spot.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 18))),
              Text(spot.distanceText, style: LoclType.meta),
            ]),
            Text(spot.categoryLabel, maxLines: 1, style: LoclType.meta),
            const SizedBox(height: 6),
            // Genau ein sichtbarer Grund, warum der Spot hier steht.
            Row(children: [
              if (fr.isNotEmpty) ...[
                LoclAvatarStack(avatars: [for (final p in fr.take(3)) personAvatarOf(p, size: 22)], size: 22),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(live.reason(spot),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink, fontWeight: FontWeight.w700)),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.dot = false, this.dark = false});
  final String text;
  final bool dot;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: dark ? const Color(0xFF111111) : LoclColors.pureWhite, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) ...[const LiveDot(size: 7), const SizedBox(width: 5)],
          Text(text, style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: dark ? LoclColors.pureWhite : const Color(0xFF111111))),
        ]),
      );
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

/// Ladezustand des Feeds: ruhig pulsierende Platzhalter, bis alles da ist.
class _FeedSkeleton extends StatefulWidget {
  const _FeedSkeleton();
  @override
  State<_FeedSkeleton> createState() => _FeedSkeletonState();
}

class _FeedSkeletonState extends State<_FeedSkeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _box(double w, double h, {double r = 14, bool circle = false}) => Container(
        width: w,
        height: h,
        decoration:
            BoxDecoration(color: LoclColors.line, borderRadius: circle ? null : BorderRadius.circular(r), shape: circle ? BoxShape.circle : BoxShape.rectangle),
      );

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [for (var i = 0; i < 5; i++) Padding(padding: const EdgeInsets.only(right: 12), child: _box(58, 58, circle: true))]),
            const SizedBox(height: 26),
            _box(150, 20),
            const SizedBox(height: 12),
            Row(children: [_box(230, 150, r: 22), const SizedBox(width: 10), Expanded(child: _box(100, 150, r: 22))]),
            const SizedBox(height: 26),
            _box(220, 20),
            const SizedBox(height: 12),
            for (var i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(bottom: 12), child: _box(double.infinity, 190, r: 22)),
            Center(child: Text('Wir schauen, was in deiner Nähe los ist …', style: LoclType.meta)),
          ]),
        ),
      );
}

/// "Bist du gerade hier?": automatisch, wenn man an einem Spot steht.
class _HereCard extends StatelessWidget {
  const _HereCard({required this.spot, required this.onDone});
  final LoclSpot spot;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: SoftCard(
        color: LoclColors.cream,
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(children: [
          Icon(Icons.where_to_vote_rounded, color: LoclColors.ink),
          const SizedBox(width: 10),
          Expanded(child: Text('Bist du bei ${spot.name}?', maxLines: 2, style: LoclType.textStrong)),
          TextButton(onPressed: () { store.declineHere(spot.id); onDone(); }, child: Text('Nein', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
          LoclButton(
            label: 'Ja',
            height: 36,
            variant: LoclButtonVariant.dark,
            onPressed: () async {
              onDone();
              try {
                await store.checkInHere(spot);
                if (context.mounted) showLoclSnack(context, 'Eingecheckt. Deine Freunde sehen 2 Stunden, dass du hier bist.');
              } catch (e) {
                if (context.mounted) showLoclSnack(context, errorText(e));
              }
            },
          ),
        ]),
      ),
    );
  }
}

class _FriendsToggle extends StatelessWidget {
  const _FriendsToggle({required this.on, required this.friends, required this.onTap});
  final bool on;
  final List<LoclPerson> friends;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        toggled: on,
        label: 'Nur Freunde',
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 34,
            padding: const EdgeInsets.fromLTRB(4, 0, 12, 0),
            decoration: BoxDecoration(
              color: on ? LoclColors.pink : LoclColors.white,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: on ? LoclColors.pink : LoclColors.line, width: 1.5),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              LoclAvatarStack(avatars: [for (final p in friends) personAvatarOf(p, size: 24)], size: 24),
              const SizedBox(width: 6),
              Text('Freunde', style: LoclType.textStrong.copyWith(fontSize: 13, color: on ? Colors.white : LoclColors.ink)),
            ]),
          ),
        ),
      );
}

/// Einmalige Erklärung oben im Feed: dale in drei Zeilen.
class _ExplainCard extends StatelessWidget {
  const _ExplainCard({required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
        decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('So funktioniert dale', style: LoclType.textStrong.copyWith(fontSize: 17)),
          const SizedBox(height: 8),
          for (final (i, t) in const [
            (Icons.bolt_rounded, 'Sieh, was gerade um dich los ist: Freunde, Momente, Andrang.'),
            (Icons.directions_walk_rounded, 'Mach bei Aktivitäten mit oder starte selbst eine.'),
            (Icons.photo_camera_outlined, 'Poste Momente direkt vor Ort, 24 Stunden sichtbar.'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Icon(i, size: 18, color: LoclColors.pink),
                const SizedBox(width: 8),
                Expanded(child: Text(t, style: LoclType.text)),
              ]),
            ),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: onDone, child: const Text('Verstanden'))),
        ]),
      );
}

/// Hinweis, wenn Mitteilungen abgelehnt wurden: ohne sie verpasst man Zusagen.
class _PushBanner extends StatelessWidget {
  const _PushBanner({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Icon(Icons.notifications_off_outlined, color: LoclColors.ink),
          const SizedBox(width: 10),
          Expanded(child: Text('Mitteilungen sind aus. So verpasst du, wenn jemand mitkommt.', style: LoclType.text)),
          TextButton(onPressed: PushService.openSettings, child: const Text('Aktivieren')),
          IconButton(onPressed: onClose, icon: const Icon(Icons.close_rounded, size: 18), tooltip: 'Ausblenden'),
        ]),
      );
}
