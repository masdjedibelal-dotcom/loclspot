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
const homeFilters = <(String, String?)>[
  ('Alles', null),
  ('Freunde dort', 'friends'),
  ('Wer kommt mit?', 'meetups'),
  ('Events', 'events'),
  ('Kaffee', 'cafe'),
  ('Essen', 'food'),
  ('Bars', 'bar'),
  ('Clubs', 'nightlife'),
  ('Parks & Seen', 'outdoor'),
  ('Museen & Kunst', 'culture'),
];

const _windows = ['Jetzt', 'Heute Abend', 'Wochenende'];

class _HomeScreenState extends State<HomeScreen> {
  bool _feed = true;
  String? _filter;
  int _window = 0;
  String? _focus;
  final _pages = PageController(viewportFraction: 0.82);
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
    final ok = _matcher(_filter, live);
    final list = context.store.located
        .where((s) => (_filter != null || !s.isVenue || live.badge.containsKey(s.id)) && ok(s))
        .toList()
      ..sort((a, b) => live.rank(b).compareTo(live.rank(a)));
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
          RoundIconButton(
            icon: Icons.mail_outline_rounded,
            label: 'Nachrichten',
            glass: !_feed,
            onPressed: () async {
              if (!await ensureSignedIn(context, reason: 'Melde dich an, um Nachrichten zu sehen.')) return;
              if (mounted) LoclRoutes.inbox(context);
            },
          ),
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
          center: (store.lat, store.lng),
          me: store.me,
          myPosition: store.hasLocation ? (store.lat, store.lng) : null,
          focus: _focus,
          padding: EdgeInsets.only(top: top + 150, bottom: 250),
          maxPins: 12,
          searchButton: true,
          onSpotTap: (s) => LoclRoutes.spot(context, s),
          rank: live.rank,
          onAreaChanged: (la, ln) => store.exploreArea(la, ln),
          onVisible: (v) {
            store.ensureInfo(v.where((s) => !s.hasName).toList());
            store.ensureCovers(v);
          },
        ),
      ),
      // Oben: Kopf, Live-Ticker, Filter
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Padding(
          padding: EdgeInsets.only(top: top),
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
      // Unten: Zeitfenster und Wischkarten, synchron mit der Karte
      Positioned(
        left: 0,
        right: 0,
        bottom: tabBarSpace(context) - 6,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(children: [
              _WindowTabs(
                index: _window,
                onChanged: (i) {
                  setState(() {
                    _window = i;
                    _focus = null;
                  });
                  if (_pages.hasClients) _pages.jumpToPage(0);
                },
              ),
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
                            kind: 'Ruhig gerade',
                            title: 'Sei der Erste vor Ort',
                            sub: 'Poste einen Moment oder starte ein Treffen',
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
          '${m.host.firstName} sucht ${m.activity == null ? 'Leute' : 'Leute für ${m.activity}'}',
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
  List<_NowItem> _nowItems(LiveNow live) {
    final store = context.store;
    final now = store.now;
    final items = <_NowItem>[];
    final today = DateTime(now.year, now.month, now.day);
    bool inWindow(DateTime t) => switch (_window) {
          0 => t.isBefore(now.add(const Duration(hours: 2))) && t.isAfter(now.subtract(const Duration(hours: 3))),
          1 => DateTime(t.year, t.month, t.day) == today && t.hour >= 17,
          _ => t.weekday >= DateTime.saturday && t.isAfter(now) && t.difference(now).inDays < 7,
        };
    for (final m in store.meetups.where((m) => m.startsAt == null ? _window == 0 : inWindow(m.startsAt!))) {
      final s = m.spotId == null ? null : store.spot(m.spotId!);
      items.add(_NowItem(
        kind: '${m.activity ?? 'Wer kommt mit?'} · ${meetupWhen(m, now)}',
        title: '${m.host.firstName} sucht Leute',
        sub: [if (s != null && s.hasName) s.name, if (s != null) s.distanceText].where((e) => e.isNotEmpty).join(' · '),
        spot: s,
        person: m.host,
        onTap: () => showMeetup(context, m),
      ));
    }
    for (final e in store.events.where((e) => (_window == 0 && e.isLive(now)) || inWindow(e.start))) {
      final s = store.spot(e.spotId);
      items.add(_NowItem(
        kind: e.isLive(now) ? 'Event · läuft gerade' : 'Event · ${e.dayShort} ${hm(e.start)}',
        title: e.title,
        sub: [if (s != null && s.hasName) s.name, if (s != null) s.distanceText].where((x) => x.isNotEmpty).join(' · '),
        spot: s,
        time: hm(e.start),
        onTap: () => LoclRoutes.event(context, e),
      ));
    }
    if (_window == 0) {
      final spots = store.located.where((s) => s.hasName && (live.count(s.id) > 0 || live.friends.containsKey(s.id))).toList()
        ..sort((a, b) => live.rank(b).compareTo(live.rank(a)));
      for (final s in spots.take(8)) {
        final fr = live.friends[s.id] ?? const <LoclPerson>[];
        items.add(_NowItem(
          kind: fr.isNotEmpty ? 'Freunde dort' : 'Gerade los',
          title: s.name,
          sub: fr.isNotEmpty
              ? '${fr.map((p) => p.firstName).take(2).join(', ')}${fr.length > 2 ? ' + ${fr.length - 2}' : ''} ${fr.length == 1 ? 'ist' : 'sind'} da'
              : '${live.count(s.id)} Leute · ${s.distanceText}',
          spot: s,
          image: live.photo[s.id] ?? store.coverFor(s),
          onTap: () => LoclRoutes.spot(context, s),
        ));
      }
    } else if (items.isEmpty) {
      // Nichts geplant: Spots, die zum Zeitfenster passen.
      final cats = _window == 1 ? {'bar', 'nightlife', 'food'} : {'outdoor', 'cafe', 'culture'};
      final spots = store.located.where((s) => s.hasName && cats.contains(s.category)).toList()..sort((a, b) => live.rank(b).compareTo(live.rank(a)));
      for (final s in spots.take(6)) {
        items.add(_NowItem(
          kind: _window == 1 ? 'Für heute Abend' : 'Fürs Wochenende',
          title: s.name,
          sub: s.meta,
          spot: s,
          image: store.coverFor(s),
          onTap: () => LoclRoutes.spot(context, s),
        ));
      }
    }
    return items;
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
          _PeopleStories(live: live),
          _SectionTitle(
            title: 'Wer kommt mit?',
            action: '+ Leute suchen',
            onAction: () => startMeetupAnywhere(context),
          ),
          SizedBox(
            height: 188,
            child: store.meetups.isEmpty && todayEvents.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: EmptyCard(
                      title: 'Noch niemand sucht Leute',
                      text: 'Such Leute für Tennis, Laufen, Tanzen oder ein Bier. Ort und Zeit kannst du offen lassen.',
                      action: 'Leute suchen',
                      onAction: () => startMeetupAnywhere(context),
                    ),
                  )
                : ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final m in store.meetups) Padding(padding: const EdgeInsets.only(right: 10), child: MeetupMini(meetup: m)),
                      for (final e in todayEvents.take(6)) Padding(padding: const EdgeInsets.only(right: 10), child: _EventMini(event: e)),
                    ],
                  ),
          ),
          _SectionTitle(title: 'Wo ist gerade was los', note: 'Freunde zuerst'),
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
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? LoclColors.ink : LoclColors.white,
              borderRadius: BorderRadius.circular(17),
              boxShadow: const [BoxShadow(color: Color(0x1A111111), blurRadius: 8, offset: Offset(0, 2))],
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
            if (lines.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('Sei der Erste vor Ort und poste einen Moment.', style: LoclType.text)),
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
    final text = line?.$1 ?? 'Hier ist es gerade ruhig. Sei der Erste vor Ort.';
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

class _WindowTabs extends StatelessWidget {
  const _WindowTabs({required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: LoclColors.white,
          borderRadius: BorderRadius.circular(21),
          boxShadow: const [BoxShadow(color: Color(0x1F111111), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < _windows.length; i++)
            Semantics(
              button: true,
              selected: i == index,
              label: _windows[i],
              excludeSemantics: true,
              child: Pressable(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == index ? LoclColors.pink : Colors.transparent, borderRadius: BorderRadius.circular(18)),
                  child: Text(_windows[i], style: LoclType.textStrong.copyWith(fontSize: 13, color: i == index ? LoclColors.pureWhite : LoclColors.ink)),
                ),
              ),
            ),
        ]),
      );
}

class _NowItem {
  _NowItem({required this.kind, required this.title, required this.sub, required this.onTap, this.spot, this.person, this.time, this.image});
  final String kind;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final LoclSpot? spot;
  final LoclPerson? person;
  final String? time;
  final String? image;
}

class _NowCard extends StatelessWidget {
  const _NowCard({required this.item});
  final _NowItem item;

  @override
  Widget build(BuildContext context) {
    final s = item.spot;
    final Widget lead;
    if (item.person != null) {
      lead = Container(
        color: LoclColors.lilac,
        alignment: Alignment.center,
        child: personAvatarOf(item.person!, size: 44),
      );
    } else if (item.time != null) {
      lead = Container(
        color: const Color(0xFF111111),
        alignment: Alignment.center,
        child: Text(item.time!, style: LoclType.heading.copyWith(fontSize: 20, color: LoclColors.pureWhite)),
      );
    } else if (item.image != null) {
      lead = Image.network(item.image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: s?.mood.color));
    } else {
      lead = Container(color: s?.mood.color ?? LoclColors.lilac);
    }
    return SoftCard(
      padding: const EdgeInsets.all(10),
      onTap: item.onTap,
      child: Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox(width: 84, height: 84, child: lead)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.kind.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LoclType.meta.copyWith(fontSize: 10.5, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: LoclColors.pink)),
            const SizedBox(height: 3),
            Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 16)),
            const SizedBox(height: 2),
            Text(item.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.meta),
          ]),
        ),
      ]),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action, this.onAction, this.note});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 14, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: LoclType.heading.copyWith(fontSize: 20))),
          if (note != null) Text(note!, style: LoclType.meta.copyWith(fontWeight: FontWeight.w700)),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(action!, style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
            ),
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
    final others = [for (final l in othersBySpot.values) l.first];
    final order = [...friends, ...others];
    final spotOrder = <String>[];
    for (final m in order) {
      if (!spotOrder.contains(m.spotId)) spotOrder.add(m.spotId);
    }

    void invite() => SharePlus.instance.share(ShareParams(
          text: 'Ich bin auf dale: sehen, was gerade wirklich in deiner Nähe los ist.\nhttps://apps.apple.com/app/id6845815702',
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
                Text('Sei der Erste und poste einen Moment vor Ort.', style: LoclType.meta),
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
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: friend ? LoclColors.pink : LoclColors.line, width: 3)),
                child: personAvatarOf(m.author, size: 54),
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
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: LoclColors.ink, width: 2.5)),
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
    final photos = moments.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl!).take(3).toList();
    final cover = store.coverFor(spot);
    final count = live.count(spot.id);
    final fr = live.friends[spot.id] ?? const <LoclPerson>[];
    final badge = live.badge[spot.id];

    Widget tile(String? url) => Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 132,
              color: spot.mood.color,
              alignment: Alignment.center,
              child: url != null
                  ? Image.network(url, width: double.infinity, height: 132, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                  : Text(spot.moodWord, style: LoclType.heading.copyWith(color: spot.mood.onColor)),
            ),
          ),
        );

    final images = photos.isNotEmpty ? photos : [cover];
    return SoftCard(
      padding: const EdgeInsets.all(8),
      radius: 24,
      onTap: () => LoclRoutes.spot(context, spot),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onTap: moments.isEmpty ? null : () => LoclRoutes.moments(context, [spot.id]),
          child: Stack(children: [
            Row(children: [
              for (var i = 0; i < images.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                tile(images[i]),
              ],
            ]),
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
