import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/assistant_button.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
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
    'Live jetzt': 'live',
    'Heute los': 'events',
    'Kaffee': 'cafe',
    'Drinks': 'bar',
    'Essen': 'food',
    'Draußen': 'outdoor',
    'Kultur': 'culture',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = context.store;
      store.ensureInfo(store.nearby.take(40).toList());
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = store.momentsBySpot.keys.toSet();
    final f = _filters[_filter];
    final eventSpots = {
      for (final e in store.events)
        if (e.isLive(store.now) || store.eventsOn(store.now).contains(e)) e.spotId,
    };
    final spots = store.located.where((s) {
      if (f == null) return true;
      if (f == 'live') return live.contains(s.id);
      if (f == 'events') return eventSpots.contains(s.id);
      if (f == 'bar') return s.category == 'bar' || s.category == 'nightlife';
      return s.category == f;
    }).toList();
    final named = (_visible.isEmpty ? spots.where((s) => s.hasName).take(20) : _visible.where((s) => s.hasName)).toList();

    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: SpotMap(
            spots: spots, live: live, heat: store.heat,
            people: {
              for (final e in store.momentsBySpot.entries)
                if (e.value.isNotEmpty) e.key: e.value.first.author,
            },
            center: (store.lat, store.lng),
            onSpotTap: (s) => LoclRoutes.spot(context, s),
            rank: (s) => store.daleScore(s) - (s.distanceKm ?? 0) * 0.3,
            onAreaChanged: (la, ln) => store.exploreArea(la, ln),
            onVisible: (v) {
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
                        Text('Spots, Leute, Listen', style: LoclType.meta.copyWith(fontSize: 15)),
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
                      if (name != 'Heute los' || eventSpots.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: LoclChip(label: name, height: 38, selected: _filter == name, onTap: () => setState(() => _filter = name)),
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
          child: named.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: EmptyCard(title: 'Hier ist gerade nichts', text: 'Probier einen anderen Filter.', icon: Icons.map_outlined),
                )
              : SpotCarousel(key: ValueKey(named.first.id), spots: named),
        ),
      ]),
    );
  }
}
