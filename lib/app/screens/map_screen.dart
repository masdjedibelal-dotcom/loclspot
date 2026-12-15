import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/assistant_button.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../data/live_now.dart';
import '../widgets/spot_map.dart';
import 'shell_screen.dart';

/// Karte: eigener Tab (oder als Seite geöffnet). Live-Ebene aus Momenten
/// und Check-ins, Events von heute als eigener Filter, unten ein Karussell.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.inTab = false});

  /// Als Tab: ohne Zurück-Knopf, Karussell über der Tab-Leiste.
  final bool inTab;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  String _filter = 'Alle';
  List<LoclSpot> _visible = [];

  static const _filters = {
    'Alle': null,
    'Freunde': 'friends',
    'Jetzt': 'live',
    'Heute': 'events',
    'Kaffee': 'cafe',
    'Essen': 'food',
    'Bars': 'bar',
    'Clubs': 'nightlife',
    'Parks & Seen': 'outdoor',
    'Museen & Kunst': 'culture',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = context.store;
      store.ensureInfo(store.nearby.take(20).toList(), prefetch: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = store.momentsBySpot.keys.toSet();
    final f = _filters[_filter];
    // Freunde nur dort, wo sie in den letzten 2 Stunden vor Ort gepostet haben.
    // Kein Live-Standort: niemand wird ständig geortet.
    final friendAt = <String, LoclMoment>{};
    for (final e in store.momentsBySpot.entries) {
      for (final m in e.value) {
        if (!store.following.contains(m.author.id) || store.now.difference(m.createdAt).inMinutes >= 120) continue;
        final cur = friendAt[e.key];
        if (cur == null || m.createdAt.isAfter(cur.createdAt)) friendAt[e.key] = m;
      }
    }
    final eventSpots = {
      for (final e in store.events)
        if (e.isLive(store.now) || store.eventsOn(store.now).contains(e)) e.spotId,
    };
    final spots = store.located.where((s) {
      if (f == null) return true;
      if (f == 'live') return live.contains(s.id);
      if (f == 'friends') return friendAt.containsKey(s.id);
      if (f == 'events') return eventSpots.contains(s.id);
      if (f == 'culture') return s.category == 'culture' && !s.isVenue;
      return s.category == f;
    }).toList();
    // Nach einem Filterwechsel sofort die passenden Orte zeigen, nicht die alten.
    final visibleNow = _visible.where((s) => spots.contains(s)).toList();
    final named = (visibleNow.isEmpty
            ? (spots.where((s) => s.hasName).toList()
                  ..sort((a, b) => (store.daleScore(b) + store.mapBoost(b) - (b.distanceKm ?? 0) * 0.3).compareTo(store.daleScore(a) + store.mapBoost(a) - (a.distanceKm ?? 0) * 0.3)))
                .take(10)
            : visibleNow.where((s) => s.hasName))
        .toList();

    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: SpotMap(
            spots: spots, pins: LiveNow.of(store).pins, heat: store.heat,
            me: store.me, myPosition: store.hasLocation ? (store.lat, store.lng) : null,
            center: (store.lat, store.lng),
            onSpotTap: (s) => LoclRoutes.spot(context, s),
            rank: (s) => store.daleScore(s) + store.mapBoost(s) - (s.distanceKm ?? 0) * 0.3,
            maxPins: 10,
            searchButton: true,
            padding: const EdgeInsets.only(top: 192, bottom: 300),
            onAreaChanged: (la, ln) => store.exploreArea(la, ln),
            onVisible: (v) {
              // Namen nur für die sichtbaren Orte nachladen.
              store.ensureInfo(v.where((s) => !s.hasName).toList());
              if (mounted) setState(() => _visible = v);
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (!widget.inTab) ...[
                  const BackButtonRound(glass: true),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: GestureDetector(
                    onTap: () => LoclRoutes.search(context),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: LoclColors.white, borderRadius: BorderRadius.circular(999),
                        boxShadow: const [BoxShadow(color: Color(0x1F111111), blurRadius: 22, offset: Offset(0, 8))],
                      ),
                      child: Row(children: [
                        Icon(Icons.search_rounded, color: LoclColors.ink),
                        const SizedBox(width: 10),
                        Flexible(child: Text('Spots, Leute, Gruppen, Listen', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 15))),
                      ]),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final name in _filters.keys)
                      if ((name != 'Heute' || eventSpots.isNotEmpty) && (name != 'Freunde' || friendAt.isNotEmpty))
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: LoclChip(label: name, height: 38, selected: _filter == name, onTap: () => setState(() {
                          _filter = name;
                          _visible = [];
                        })),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Align(alignment: Alignment.centerRight, child: AssistantButton()),
            ]),
          ),
        ),
        Positioned(
          left: 0, right: 0,
          bottom: widget.inTab ? tabBarSpace(context) - 10 : MediaQuery.paddingOf(context).bottom + 16,
          child: f == 'friends'
              ? _FriendsCarousel(entries: [
                  for (final e in friendAt.entries)
                    if (store.spot(e.key) != null) (e.value, store.spot(e.key)!),
                ]..sort((a, b) => b.$1.createdAt.compareTo(a.$1.createdAt)))
              : named.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: EmptyCard(title: 'Gerade nichts in diesem Filter', icon: DaleIcons.map),
                )
              : SpotCarousel(key: ValueKey(named.first.id), spots: named),
        ),
      ]),
    );
  }
}

/// Unten bei "Freunde": Personen statt Orte. Tipp öffnet die Person.
class _FriendsCarousel extends StatelessWidget {
  const _FriendsCarousel({required this.entries});
  final List<(LoclMoment, LoclSpot)> entries;

  @override
  Widget build(BuildContext context) {
    final now = context.store.now;
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final (m, spot) = entries[i];
          return Pressable(
            onTap: () => LoclRoutes.person(context, m.author),
            child: Container(
              width: 240,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: LoclColors.white, borderRadius: BorderRadius.circular(22),
                boxShadow: const [BoxShadow(color: Color(0x1F111111), blurRadius: 22, offset: Offset(0, 8))],
              ),
              child: Row(children: [
                personAvatarOf(m.author, size: 52, ring: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(m.author.firstName, style: LoclType.textStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('bei ${spot.name}', style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(m.agoText(now), style: LoclType.meta.copyWith(fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}
