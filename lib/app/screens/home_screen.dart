import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import '../widgets/spot_map.dart';
import 'shell_screen.dart';

/// Home ist die Karte: oben Storys und Filter, darunter die Karte mit
/// Live-Pins und Freunden, unten ein Blatt mit genau den Orten, die man auf
/// der Karte sieht. Nachrichten über den Briefkasten oben rechts.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Filter auf der Karte. Der zweite Wert ist der interne Schlüssel.
const homeFilters = <(String, String?)>[
  ('Alle', null),
  ('Freunde', 'friends'),
  ('Live jetzt', 'live'),
  ('Events', 'events'),
  ('Kaffee', 'cafe'),
  ('Essen', 'food'),
  ('Bars', 'bar'),
  ('Clubs', 'nightlife'),
  ('Parks & Seen', 'outdoor'),
  ('Museen & Kunst', 'culture'),
];

class _HomeScreenState extends State<HomeScreen> {
  String? _filter;
  List<LoclSpot> _visible = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = context.store;
      store.ensureInfo(store.nearby.take(30).toList());
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final bySpot = store.momentsBySpot;
    final live = bySpot.keys.toSet();

    // Storys: Freunde zuerst, dann die frischesten Momente (auch von Nicht-Freunden).
    DateTime newest(String id) => bySpot[id]!.map((m) => m.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);
    bool friends(String id) => bySpot[id]!.any((m) => store.following.contains(m.author.id));
    final momentSpotIds = bySpot.keys.where((id) => store.spot(id) != null).toList()
      ..sort((a, b) {
        final f = (friends(b) ? 1 : 0) - (friends(a) ? 1 : 0);
        return f != 0 ? f : newest(b).compareTo(newest(a));
      });
    final barSpots = momentSpotIds.map(store.spot).whereType<LoclSpot>().toList();

    // Freunde nur dort, wo sie in den letzten 2 Stunden vor Ort gepostet haben.
    final friendAt = <String, LoclMoment>{};
    for (final e in bySpot.entries) {
      for (final m in e.value) {
        if (!store.following.contains(m.author.id) || now.difference(m.createdAt).inMinutes >= 120) continue;
        final cur = friendAt[e.key];
        if (cur == null || m.createdAt.isAfter(cur.createdAt)) friendAt[e.key] = m;
      }
    }
    // Events: offizielle und selbst gestartete von heute, dazu spontane Treffen.
    final todayEvents = [
      ...store.events.where((e) => e.isLive(now)),
      ...store.eventsOn(now).where((e) => !e.isLive(now)),
    ];
    final eventSpots = {for (final e in todayEvents) e.spotId, for (final m in store.meetups) m.spotId};

    final f = _filter;
    final spots = store.located.where((s) {
      if (f == null) return true;
      if (f == 'friends') return friendAt.containsKey(s.id);
      if (f == 'live') return live.contains(s.id) || (store.live[s.id] ?? 0) > 0;
      if (f == 'events') return eventSpots.contains(s.id);
      if (f == 'culture') return s.category == 'culture' && !s.isVenue;
      return s.category == f;
    }).toList();
    double rank(LoclSpot s) =>
        store.daleScore(s) + (store.live[s.id] ?? 0) * 2 + (bySpot[s.id]?.length ?? 0) * 3 - (s.distanceKm ?? 0) * 0.3;
    final visibleNow = _visible.where(spots.contains).toList();
    final listed = (visibleNow.isNotEmpty ? visibleNow : (spots.toList()..sort((a, b) => rank(b).compareTo(rank(a)))).take(15).toList())
        .where((s) => s.hasName)
        .toList();

    final liveTotal = store.live.values.fold<int>(0, (a, b) => a + b);
    final lastHour = store.moments.where((m) => now.difference(m.createdAt).inMinutes < 60).length;
    final top = MediaQuery.paddingOf(context).top;
    const headerH = 56.0 + 112 + 46;

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        Positioned.fill(
          child: SpotMap(
            spots: spots,
            live: live,
            heat: store.heat,
            people: {for (final e in friendAt.entries) e.key: e.value.author},
            center: (store.lat, store.lng),
            padding: EdgeInsets.only(top: top + headerH, bottom: MediaQuery.sizeOf(context).height * 0.3),
            maxPins: 15,
            searchButton: true,
            onSpotTap: (s) => LoclRoutes.spot(context, s),
            rank: rank,
            onAreaChanged: (la, ln) => store.exploreArea(la, ln),
            onVisible: (v) {
              store.ensureInfo(v.where((s) => !s.hasName).toList());
              if (mounted) setState(() => _visible = v);
            },
          ),
        ),
        // Oben: Logo, Suche, Briefkasten, Storys, Filter
        Positioned(
          left: 0, right: 0, top: 0,
          child: Container(
            padding: EdgeInsets.only(top: top),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [LoclColors.white, LoclColors.white, LoclColors.white.withValues(alpha: 0)],
                stops: const [0, 0.8, 1],
              ),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 14, 2),
                child: Row(children: [
                  const Expanded(child: Row(children: [DaleGlyph(size: 30), SizedBox(width: 6), DaleWordmark(size: 30)])),
                  RoundIconButton(icon: Icons.search_rounded, label: 'Suchen', onPressed: () => LoclRoutes.search(context)),
                  const SizedBox(width: 8),
                  RoundIconButton(
                    icon: Icons.mail_outline_rounded, label: 'Nachrichten',
                    onPressed: () async {
                      if (!await ensureSignedIn(context, reason: 'Melde dich an, um Nachrichten zu sehen.')) return;
                      if (context.mounted) LoclRoutes.inbox(context);
                    },
                  ),
                ]),
              ),
              _MomentsBar(spots: barSpots, bySpot: bySpot, momentSpotIds: momentSpotIds),
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
                  children: [
                    for (final (label, key) in homeFilters)
                      if ((key != 'friends' || friendAt.isNotEmpty) && (key != 'events' || eventSpots.isNotEmpty))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: LoclChip(
                            label: label, height: 36, selected: _filter == key,
                            onTap: () => setState(() {
                              _filter = key;
                              _visible = [];
                            }),
                          ),
                        ),
                  ],
                ),
              ),
            ]),
          ),
        ),
        // Unten: Blatt mit dem, was im Kartenausschnitt los ist
        DraggableScrollableSheet(
          initialChildSize: 0.3,
          minChildSize: 0.16,
          maxChildSize: 0.86,
          snap: true,
          snapSizes: const [0.3],
          builder: (context, controller) => Container(
            decoration: BoxDecoration(
              color: LoclColors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: const [BoxShadow(color: Color(0x26111111), blurRadius: 30, offset: Offset(0, -8))],
            ),
            child: ListView(
              controller: controller,
              padding: EdgeInsets.only(bottom: tabBarSpace(context)),
              children: [
                Center(
                  child: Container(
                    width: 40, height: 5, margin: const EdgeInsets.only(top: 10, bottom: 8),
                    decoration: BoxDecoration(color: LoclColors.line, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                  child: Row(children: [
                    if (liveTotal > 0 || lastHour > 0) ...[const LiveDot(), const SizedBox(width: 8)],
                    Expanded(
                      child: Text(
                        _sheetTitle(f, liveTotal, lastHour, friendAt.length),
                        style: LoclType.heading.copyWith(fontSize: 19),
                        maxLines: 2,
                      ),
                    ),
                  ]),
                ),
                if (f == 'friends')
                  for (final e in (friendAt.entries.toList()..sort((a, b) => b.value.createdAt.compareTo(a.value.createdAt))))
                    if (store.spot(e.key) != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: SoftCard(
                          padding: const EdgeInsets.all(10),
                          onTap: () => LoclRoutes.person(context, e.value.author),
                          child: Row(children: [
                            personAvatarOf(e.value.author, size: 48, ring: true),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(e.value.author.firstName, style: LoclType.textStrong),
                                Text('bei ${store.spot(e.key)!.name} · ${e.value.agoText(now)}', style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ]),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ]),
                        ),
                      )
                    else
                      const SizedBox.shrink()
                else if (f == 'events') ...[
                  for (final e in todayEvents)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: EventCard(
                        event: e, spot: store.spot(e.spotId), live: e.isLive(now),
                        liveMoments: bySpot[e.spotId]?.length ?? 0, going: store.isGoing(e.id),
                      ),
                    ),
                  for (final m in store.meetups)
                    Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: MeetupCard(meetup: m, width: double.infinity)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                    child: LoclButton(label: 'Alle Events', variant: LoclButtonVariant.soft, expand: true, onPressed: () => LoclRoutes.events(context)),
                  ),
                ] else if (listed.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    child: Text(store.loading ? 'Lädt …' : 'Hier ist gerade nichts. Verschieb die Karte oder probier einen anderen Filter.',
                        style: LoclType.meta.copyWith(fontSize: 14)),
                  )
                else ...[
                  for (final s in listed) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: _SpotRow(spot: s)),
                  const Padding(padding: EdgeInsets.fromLTRB(18, 4, 18, 0), child: GoogleAttribution()),
                ],
              ],
            ),
          ),
        ),
      ]),
    );
  }

  String _sheetTitle(String? f, int liveTotal, int lastHour, int friends) => switch (f) {
        'friends' => friends == 1 ? '1 Freund gerade unterwegs' : '$friends Freunde gerade unterwegs',
        'events' => 'Events heute',
        _ when liveTotal > 0 || lastHour > 0 => [
            if (liveTotal > 0) '$liveTotal ${liveTotal == 1 ? 'Person' : 'Leute'} unterwegs',
            if (lastHour > 0) '$lastHour ${lastHour == 1 ? 'Moment' : 'Momente'} in der letzten Stunde',
          ].join(' · '),
        _ => 'Was ist um dich los',
      };
}

class _MomentsBar extends StatelessWidget {
  const _MomentsBar({required this.spots, required this.bySpot, required this.momentSpotIds});
  final List<LoclSpot> spots;
  final Map<String, List<LoclMoment>> bySpot;
  final List<String> momentSpotIds;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          _BarItem(
            label: 'Du bist hier',
            sub: 'Posten',
            onTap: () => LoclRoutes.camera(context),
            child: Container(
              width: 62, height: 62,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: LoclColors.line, width: 2.5),
              ),
              child: const Icon(Icons.photo_camera_outlined, color: LoclColors.pink, size: 26),
            ),
          ),
          for (final s in spots)
            _BarItem(
              label: bySpot[s.id]?.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b).author.firstName ?? s.name,
              sub: bySpot.containsKey(s.id) ? s.name : s.distanceText,
              onTap: bySpot.containsKey(s.id)
                  ? () => LoclRoutes.moments(context, momentSpotIds, start: momentSpotIds.indexOf(s.id))
                  : () => LoclRoutes.spot(context, s),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: bySpot.containsKey(s.id) ? LoclColors.pink : LoclColors.line, width: 3),
                ),
                child: Builder(builder: (_) {
                  final url = bySpot[s.id]?.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl!).firstOrNull;
                  final author = bySpot[s.id]?.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b).author;
                  final tile = Container(
                    width: 52, height: 52,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(color: s.mood.color, borderRadius: BorderRadius.circular(18)),
                    alignment: Alignment.bottomCenter,
                    padding: url == null ? const EdgeInsets.only(bottom: 4) : EdgeInsets.zero,
                    child: url != null
                        ? Image.network(url, width: 52, height: 52, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox())
                        : Text(s.moodWord, maxLines: 1, overflow: TextOverflow.clip,
                            style: LoclType.card.copyWith(fontSize: 12, color: s.mood.onColor)),
                  );
                  if (author == null) return tile;
                  // Die Person steht vorne: ihr Bild unten rechts auf dem Moment.
                  return Stack(clipBehavior: Clip.none, children: [
                    tile,
                    Positioned(
                      right: -6, bottom: -6,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(color: LoclColors.white, shape: BoxShape.circle),
                        child: personAvatarOf(author, size: 24),
                      ),
                    ),
                  ]);
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({required this.label, required this.sub, required this.child, required this.onTap});
  final String label;
  final String sub;
  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: 74,
            child: Column(children: [
              child,
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
              Text(sub, maxLines: 1, style: LoclType.meta.copyWith(fontSize: 11)),
            ]),
          ),
        ),
      );
}

/// Ein Ort im Blatt unter der Karte: Foto, Name und was dort gerade los ist.
class _SpotRow extends StatelessWidget {
  const _SpotRow({required this.spot});
  final LoclSpot spot;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final moments = store.momentsBySpot[spot.id] ?? const <LoclMoment>[];
    final live = store.live[spot.id] ?? 0;
    final meetups = store.meetups.where((m) => m.spotId == spot.id).length;
    final events = store.events.where((e) => e.spotId == spot.id && (e.isLive(store.now) || store.eventsOn(store.now).contains(e))).length;
    final img = moments.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl).firstOrNull ?? store.coverFor(spot);
    final signals = [
      if (live > 0) live == 1 ? '1 Person da' : '$live Leute da',
      if (moments.isNotEmpty) moments.length == 1 ? '1 Moment' : '${moments.length} Momente',
      if (meetups + events > 0) 'Event heute',
    ];
    return SoftCard(
      padding: const EdgeInsets.all(10),
      onTap: () => LoclRoutes.spot(context, spot),
      child: Row(children: [
        Container(
          width: 56, height: 56,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: spot.mood.color, borderRadius: BorderRadius.circular(16)),
          alignment: Alignment.center,
          child: img != null
              ? Image.network(img, width: 56, height: 56, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
              : Text(spot.moodWord.characters.first, style: LoclType.heading.copyWith(color: spot.mood.onColor)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(spot.name, style: LoclType.card.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(spot.meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (signals.isNotEmpty)
              Row(children: [
                const LiveDot(),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(signals.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
                ),
              ])
            else if (store.isTopSpot(spot))
              Text('Top bei dale', style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w700)),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }
}
