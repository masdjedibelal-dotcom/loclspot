import 'dart:async';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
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
  ('Events', 'events'),
  ('Kaffee trinken', 'cafe'),
  ('Essen gehen', 'food'),
  ('Was trinken', 'bar'),
  ('Feiern', 'nightlife'),
  ('Draußen sein', 'outdoor'),
  ('Kultur', 'culture'),
  ('Sport', 'sport'),
];


class _HomeScreenState extends State<HomeScreen> {
  bool _feed = true;
  String? _filter;
  /// Nur Spots, an denen gerade Freunde sind (unabhängig von der Kategorie).
  bool _friendsOnly = false;
  String? _focus;
  final _pages = PageController(viewportFraction: 0.82);

  /// Spots, die gerade als Pin auf der Karte stehen (Reihenfolge der Karte).
  List<String>? _shown;
  final _scroll = ScrollController();
  int _feedCount = 10;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = context.store;
      store.ensureInfo(store.nearby.take(30).toList());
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
      if (d == null || d > 0.08 || !s.hasName || _hereAsked.contains(s.id) || store.hasVisitedToday(s.id)) continue;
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
    final meetups = f == 'meetups' ? _meetupSpots() : const <String?>{};
    final events = f == 'events' ? _eventSpots() : const <String>{};
    return (s) => _matches(s, f, live, meetups, events);
  }

  bool _matches(LoclSpot s, String? f, LiveNow live, Set<String?> meetups, Set<String> events) {
    if (_friendsOnly && !live.friends.containsKey(s.id)) return false;
    if (f == null) return true;
    if (f == 'friends') return live.friends.containsKey(s.id);
    if (f == 'meetups') return meetups.contains(s.id);
    if (f == 'events') return events.contains(s.id);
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
                (key != 'events' || eventSpots.isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: floating
                    ? _FloatChip(label: label, selected: _filter == key, onTap: () => setState(() => _filter = key))
                    : LoclChip(label: label, height: 34, selected: _filter == key, onTap: () => setState(() {
                          _filter = key;
                          _feedCount = 10;
                        })),
              ),
        ],
      ),
    );
  }

  List<LoclSpot> _feedSpots(LiveNow live) {
    final store = context.store;
    List<LoclSpot> list;
    if (_filter == 'meetups' || _filter == 'events') {
      // Direkt aus den Gesuchen/Events, auch wenn der Spot nicht im Umkreis geladen ist.
      final ids = _filter == 'meetups' ? _meetupSpots().whereType<String>().toSet() : _eventSpots();
      list = [for (final id in ids) if (store.spot(id) case final s?) s];
    } else {
      final ok = _matcher(_filter, live);
      list = store.located.where((s) => (_filter != null || !s.isVenue || live.badge.containsKey(s.id)) && ok(s)).toList();
    }
    // Freunde zuerst, dann was gerade los ist.
    list.sort((a, b) {
      final fa = live.friends.containsKey(a.id) ? 1 : 0, fb = live.friends.containsKey(b.id) ? 1 : 0;
      if (fa != fb) return fb - fa;
      return live.rank(b).compareTo(live.rank(a));
    });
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
                right: 2, top: 2,
                child: IgnorePointer(
                  child: Container(
                    width: 11, height: 11,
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
    final f = _filter;
    final spots = store.located.where(_matcher(f, live)).toList();
    final items = _nowItems(live);
    final top = MediaQuery.paddingOf(context).top;
    final liveTotal = store.live.values.fold<int>(0, (a, b) => a + b) + store.moments.length;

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
              if (i >= 0 && (_pages.page?.round() ?? 0) != i) _pages.jumpToPage(i);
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
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                child: _Ticker(lines: _tickerLines(live), total: liveTotal),
              ),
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
                            kind: 'Gerade ruhig',
                            title: 'Sei als Erstes da',
                            sub: 'Poste einen Moment, damit andere sehen, was los ist',
                            onTap: () => LoclRoutes.camera(context))),
                  )
                : PageView.builder(
                    controller: _pages,
                    padEnds: false,
                    itemCount: items.length,
                    onPageChanged: (i) => setState(() => _focus = items[i].spot?.id),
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

  /// Live-Ticker: jede Zeile ist antippbar und führt zum Ort des Geschehens
  /// (Karte springt hin) bzw. öffnet Moment, Gesuch oder Event.
  List<(String, VoidCallback?)> _tickerLines(LiveNow live) {
    final store = context.store;
    final now = store.now;
    final out = <(String, VoidCallback?)>[];
    void focus(String id) => setState(() => _focus = id);
    final ms = [...store.moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final m in ms.where((m) => store.following.contains(m.author.id)).take(6)) {
      final s = store.spot(m.spotId);
      if (s != null && s.hasName) out.add(('${m.author.firstName} ist gerade bei ${s.name} · ${m.agoText(now)}', () => focus(s.id)));
    }
    for (final m in store.meetups.take(6)) {
      final s = m.spotId == null ? null : store.spot(m.spotId!);
      out.add((
        [
          '${m.host.firstName} startet ${m.activity ?? 'eine Aktivität'}',
          if (s != null && s.hasName) s.name,
          meetupWhen(m, now),
        ].join(' · '),
        () {
          if (s != null) focus(s.id);
          showMeetup(context, m);
        },
      ));
    }
    for (final e in store.events.where((e) => e.isLive(now)).take(3)) {
      final s = store.spot(e.spotId);
      out.add(('${e.title} läuft gerade${s != null && s.hasName ? ' · ${s.name}' : ''}', () => LoclRoutes.event(context, e)));
    }
    final busy = store.located.where((s) => s.hasName && live.count(s.id) > 0).toList()..sort((a, b) => live.count(b.id).compareTo(live.count(a.id)));
    if (busy.isNotEmpty) out.add(('Am meisten los: ${busy.first.name} · ${live.count(busy.first.id)} Leute', () => focus(busy.first.id)));
    for (final m in ms.where((m) => !store.following.contains(m.author.id)).take(8)) {
      final s = store.spot(m.spotId);
      if (s != null && s.hasName) {
        out.add((
          'Neuer Moment bei ${s.name} · ${m.agoText(now)}',
          () {
            focus(s.id);
            LoclRoutes.moments(context, [s.id]);
          }
        ));
      }
    }
    return out;
  }

  /// Wischkarten je Zeitfenster: Treffen, Events und Spots mit Leben.
  /// Wischkarten unter der Karte: nur Spots (was gerade los ist), mit
  /// Freunden als kleine Avatare und der Zahl der Leute vor Ort.
  List<_NowItem> _nowItems(LiveNow live) {
    final store = context.store;
    final shown = _shown;
    var spots = shown != null && shown.isNotEmpty
        ? shown.map(store.spot).whereType<LoclSpot>().toList()
        : (store.located.where((s) => s.hasName && (live.count(s.id) > 0 || live.friends.containsKey(s.id) || live.badge.containsKey(s.id))).toList()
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
    final todayEvents = [
      ...store.events.where((e) => e.isLive(store.now)),
      ...store.eventsOn(store.now).where((e) => !e.isLive(store.now) && e.start.isAfter(store.now)),
    ];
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
          if (_hereSpot() case final here?) _HereCard(spot: here, onDone: () => setState(() => _hereAsked.add(here.id))),
          _PeopleStories(live: live),
          _SectionTitle(
            title: 'Aktivitäten',
            action: 'Alle',
            onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MeetupsScreen())),
          ),
          SizedBox(
            height: 188,
            child: store.meetups.isEmpty && todayEvents.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: EmptyCard(
                      title: 'Noch keine Aktivitäten',
                      text: 'Starte was: Tennis, Laufen, Tanzen oder ein Bier. Ort und Zeit kannst du offen lassen.',
                      action: 'Aktivität starten',
                      onAction: () => startMeetupAnywhere(context),
                    ),
                  )
                : ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final m in [...store.meetups]..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)))) Padding(padding: const EdgeInsets.only(right: 10), child: Align(alignment: Alignment.topLeft, child: MeetupMini(meetup: m))),
                      for (final e in todayEvents.take(6)) Padding(padding: const EdgeInsets.only(right: 10), child: _EventMini(event: e)),
                    ],
                  ),
          ),
          _SectionTitle(title: 'Was geht in deiner Umgebung ab?'),
          Padding(padding: const EdgeInsets.only(bottom: 10), child: _filterChips(live, floating: false)),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: EmptyCard(
                title: 'Gerade nichts in diesem Filter',
                text: 'Probier einen anderen Filter oder schau auf die Karte.',
                action: 'Alles zeigen',
                onAction: () => setState(() => _filter = null),
              ),
            ),
          for (final s in shown) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12), child: _LiveSpotCard(spot: s, live: live)),
          if (shown.length < all.length)
            const Padding(padding: EdgeInsets.fromLTRB(14, 0, 14, 12), child: _LoadingRow())
          else
            const Padding(padding: EdgeInsets.fromLTRB(18, 4, 18, 0), child: GoogleAttribution()),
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

/// Live-Ticker: eine Zeile, die alle paar Sekunden wechselt.
class _Ticker extends StatefulWidget {
  const _Ticker({required this.lines, required this.total});
  final List<(String, VoidCallback?)> lines;
  final int total;
  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && widget.lines.length > 1) setState(() => _i = (_i + 1) % widget.lines.length);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  /// Ganzer Live-Ticker als Blatt: alle letzten Aktivitäten, jede springt zum Ort.
  void _showAll(BuildContext context) {
    final lines = widget.lines;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: LoclColors.white,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            Row(children: [
              const LiveDot(size: 9),
              const SizedBox(width: 8),
              Text('Gerade in deiner Nähe', style: LoclType.heading.copyWith(fontSize: 22)),
            ]),
            const SizedBox(height: 4),
            Text(widget.total > 0 ? '${widget.total} Leute und Momente live' : 'Hier ist es gerade ruhig.', style: LoclType.meta),
            const SizedBox(height: 8),
            if (lines.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('Sei als Erstes da und poste einen Moment.', style: LoclType.text)),
            for (final (text, onTap) in lines)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.bolt_rounded, color: LoclColors.pink),
                title: Text(text, style: LoclType.textStrong.copyWith(fontSize: 14)),
                trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
                onTap: onTap == null
                    ? null
                    : () {
                        Navigator.pop(c);
                        onTap();
                      },
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.lines;
    final line = lines.isEmpty ? null : lines[_i % lines.length];
    final text = line?.$1 ?? 'Hier ist es gerade ruhig. Sei als Erstes da.';
    return Semantics(
      button: true,
      label: 'Live-Ticker öffnen',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showAll(context),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: LoclColors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x1A111111), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: Row(children: [
            const LiveDot(size: 8),
            const SizedBox(width: 10),
            Expanded(
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 380),
                  transitionBuilder: (child, a) => SlideTransition(
                    position: Tween(begin: const Offset(0, 0.8), end: Offset.zero).animate(a),
                    child: FadeTransition(opacity: a, child: child),
                  ),
                  child: Align(
                    key: ValueKey(text),
                    alignment: Alignment.centerLeft,
                    child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 13)),
                  ),
                ),
              ),
            ),
            if (widget.total > 0) ...[
              const SizedBox(width: 8),
              Text('${widget.total} unterwegs', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800)),
            ],
            if (line?.$2 != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 18, color: LoclColors.grey),
            ],
          ]),
        ),
      ),
    );
  }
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
            width: 84, height: 84,
            child: item.image != null
                ? Image.network(item.image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: s?.mood.color))
                : Container(color: s?.mood.color ?? LoclColors.lilac, child: s == null ? null : Icon(categoryIcon(s.category), color: LoclColors.pink, size: 30)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.kind.toUpperCase(),
                maxLines: 1, overflow: TextOverflow.ellipsis,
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
                    for (var k = 0; k < item.friends.take(3).length; k++)
                      Positioned(left: 16.0 * k, child: personAvatarOf(item.friends[k], size: 24)),
                  ]),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  item.friends.isNotEmpty
                      ? '${item.count > item.friends.length ? item.count : item.friends.length} gerade dort${item.sub.isNotEmpty ? ' · ${item.sub}' : ''}'
                      : item.count > 0
                          ? '${item.count} gerade dort${item.sub.isNotEmpty ? ' · ${item.sub}' : ''}'
                          : item.sub,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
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
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!, style: LoclType.textStrong.copyWith(color: LoclColors.ink, fontSize: 14))),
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
    final others = [for (final l in othersBySpot.values) l.first]
      ..sort((a, b) => (spotSeenOthers(a.spotId) ? 1 : 0).compareTo(spotSeenOthers(b.spotId) ? 1 : 0));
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
            Text('vor Ort posten', maxLines: 1, style: LoclType.meta.copyWith(fontSize: 10)),
          ]),
        ),
      ),
    );

    if (order.isEmpty) {
      // Stufe 3: niemand hat in der Nähe gepostet.
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
        child: SoftCard(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            me,
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hier ist es gerade ruhig', style: LoclType.textStrong),
                Text('Sei als Erstes da und poste einen Moment vor Ort.', style: LoclType.meta),
                const SizedBox(height: 8),
                LoclButton(label: 'Freunde einladen', height: 36, variant: LoclButtonVariant.soft, onPressed: invite),
              ]),
            ),
          ]),
        ),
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
                foregroundDecoration: spotSeenOthers(m.spotId)
                    ? BoxDecoration(color: LoclColors.white.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(20))
                    : null,
                child: Container(
                  width: 54, height: 54, clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: s?.mood.color ?? LoclColors.lilac, borderRadius: BorderRadius.circular(16)),
                  child: img == null
                      ? Icon(Icons.place_rounded, color: LoclColors.ink)
                      : Image.network(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                ),
              ),
              const SizedBox(height: 5),
              Text(s?.hasName == true ? s!.name : 'In der Nähe',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
              Text(n == 1 ? m.agoText(store.now) : '$n Momente',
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

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.spot(event.spotId);
    final now = store.now;
    return SizedBox(
      width: 230,
      child: SoftCard(
        padding: EdgeInsets.zero,
        onTap: () => LoclRoutes.event(context, event),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 62,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(color: Color(0xFF111111), borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
            child: Row(children: [
              Text(event.isLive(now) ? 'LÄUFT' : 'EVENT',
                  style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: LoclColors.pureWhite)),
              const Spacer(),
              Text(hm(event.start), style: LoclType.heading.copyWith(fontSize: 22, color: LoclColors.pureWhite)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
              Text([if (s != null && s.hasName) s.name, if (s != null) s.distanceText].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
              if (event.going > 0) Text('${event.going} gehen hin', style: LoclType.meta.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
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
    final badge = live.badge[spot.id];

    Widget tile(String? url, double h, {int more = 0}) => ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: h,
            color: spot.mood.color,
            alignment: Alignment.center,
            child: Stack(fit: StackFit.expand, children: [
              if (url != null)
                Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
              else
                Center(child: Text(spot.moodWord, style: LoclType.heading.copyWith(color: spot.mood.onColor))),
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
                if (count > 0) _Pill(dot: true, text: '$count da'),
                if (badge != null) ...[const SizedBox(width: 6), _Pill(text: badge, dark: true)],
              ]),
            ),
            if (moments.isNotEmpty)
              Positioned(
                right: 8,
                top: 8,
                child: _Pill(text: moments.length == 1 ? '1 Live-Moment' : '${moments.length} Live-Momente', dark: true),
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
            if (fr.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(children: [
                LoclAvatarStack(avatars: [for (final p in fr.take(3)) personAvatarOf(p, size: 24)], size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${fr.map((p) => p.firstName).take(2).join(', ')}${fr.length > 2 ? ' + ${fr.length - 2}' : ''} ${fr.length == 1 ? 'ist' : 'sind'} da',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
            ] else if (store.isTopSpot(spot))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Top bei dale', style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800)),
              ),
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
        width: w, height: h,
        decoration: BoxDecoration(color: LoclColors.line, borderRadius: circle ? null : BorderRadius.circular(r), shape: circle ? BoxShape.circle : BoxShape.rectangle),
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
        color: LoclColors.blush,
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(children: [
          const Icon(Icons.where_to_vote_rounded, color: LoclColors.pink),
          const SizedBox(width: 10),
          Expanded(child: Text('Bist du gerade bei ${spot.name}?', maxLines: 2, style: LoclType.textStrong)),
          TextButton(onPressed: onDone, child: Text('Nein', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
          LoclButton(
            label: 'Ja',
            height: 36,
            onPressed: () async {
              onDone();
              try {
                await store.checkInHere(spot);
                if (context.mounted) showLoclSnack(context, 'Eingecheckt bei ${spot.name}. Deine Freunde sehen es.');
              } catch (_) {
                if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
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
