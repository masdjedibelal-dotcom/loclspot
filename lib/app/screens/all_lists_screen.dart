import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import 'lists_screen.dart' show createNewList;

/// System-Listen von dale (eigene Bewertung, ohne Ketten): Chip-Name, Titel,
/// Kategorie, Farbe, Symbol. Dieselben Kategorien wie die Pin-Farben.
/// Erreichbarkeit wie im Feed (Belal 13.12.): 10/20 Min. zu Fuß, 30 Min. /
/// 1 Std. Auto. Kleine Pille mit Symbol, Tipp öffnet die Auswahl.
class ReachSelect extends StatelessWidget {
  const ReachSelect({super.key, required this.km, required this.onChanged, this.options = reachOptions});
  final double km;

  /// Auswahl (Standard: alle vier; Top Spots: zwei je Kategorie).
  final List<(double, String, String)> options;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final opt = options.where((o) => o.$1 == km).firstOrNull;
    final label = opt?.$2 ?? reachLabel(km);
    final mode = opt?.$3 ?? (label.contains('Auto') ? 'car' : 'walk');
    final short = label.replaceAll(' zu Fuß', '').replaceAll(' mit dem Auto', '').replaceAll(' mit dem Rad', '').replaceAll('Min.', 'Min').trim();
    return Builder(
      builder: (b) => Semantics(
        button: true,
        label: '$label, ändern',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () async {
            final v = await showGlassMenu<double>(b, [
              for (final r in options)
                GlassMenuItem(r.$1, _modeIcon(r.$3), r.$2, selected: label == r.$2),
            ]);
            if (v != null) onChanged(v);
          },
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_modeIcon(mode), size: 16, color: Colors.white),
              const SizedBox(width: 4),
              Text(short, style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white)),
              const Icon(Icons.expand_more_rounded, size: 18, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }
}

IconData _modeIcon(String mode) => switch (mode) {
      'bike' => Icons.directions_bike_rounded,
      'car' => DaleIcons.car,
      _ => DaleIcons.walk,
    };

final systemLists = <(String, String, String, Color, IconData)>[
  ('Kaffee', 'Top Kaffee', 'cafe', LoclColors.sun, DaleIcons.cafe),
  ('Draußen', 'Parks & Seen', 'outdoor', LoclColors.mint, DaleIcons.outdoor),
  ('Sport', 'Sport & Bewegung', 'sport', LoclColors.mint, Icons.fitness_center_rounded),
  ('Drinks', 'Beste Bars', 'bar', LoclColors.violet, DaleIcons.bar),
  ('Essen', 'Bestes Essen', 'food', LoclColors.hotPink, DaleIcons.food),
  ('Kultur', 'Museen & Kunst', 'culture', LoclColors.sky, DaleIcons.culture),
  ('Nachts', 'Clubs', 'nightlife', LoclColors.ink, DaleIcons.nightlife),
];

/// "Alle" bei den Listen von Leuten: alle Listen (dale und Creator), plus
/// "Gespeichert" (gespeicherte Listen). Eigene Listen stehen im Profil.
class PeopleListsScreen extends StatefulWidget {
  const PeopleListsScreen({super.key, this.mine = false});

  /// Mit "Gespeichert" öffnen statt "Neu".
  final bool mine;

  @override
  State<PeopleListsScreen> createState() => _PeopleListsScreenState();
}

class _PeopleListsScreenState extends State<PeopleListsScreen> {
  late String _tab = widget.mine ? 'Gespeichert' : 'Neu';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mineIds = store.myLists.map((l) => l.id).toSet();
    final favorites = store.followedLists.where((l) => !mineIds.contains(l.id)).toList();
    final all = peopleLists(store.forYouLists);
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          TabHeader(
            title: 'Empfehlungen aus der Community',
            leading: const BackButtonRound(),
            actions: [AddButtonRound(label: 'Neue Liste', onPressed: () => createNewList(context))],
          ),
          Row(children: [
            for (final t in ['Neu', 'Gespeichert'])
              Padding(padding: const EdgeInsets.only(right: 8), child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t))),
          ]),
          const SizedBox(height: 14),
          if (_tab == 'Neu')
            ...listGrid(all, empty: 'Noch keine Listen von anderen')
          else if (favorites.isEmpty)
            const EmptyLine('Noch keine gespeicherten Listen', icon: Icons.bookmark_border_rounded)
          else
            ...listGrid(favorites),
        ]),
      ),
    );
  }
}

/// Listen von Leuten: dale-Listen zuerst, dann die der anderen.
List<LoclList> peopleLists(List<LoclList> forYou) => [
      ...forYou.where((l) => l.owner.username == 'dale'),
      ...forYou.where((l) => l.owner.username != 'dale'),
    ];

/// Zweispaltiges Raster aus Listen-Karten.
List<Widget> listGrid(List<LoclList> lists, {bool mine = false, String? empty}) {
  if (lists.isEmpty && empty != null) return [EmptyLine(empty)];
  final rows = <Widget>[];
  for (var i = 0; i < lists.length; i += 2) {
    rows.add(Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Expanded(child: ListCard(list: lists[i], mine: mine)),
        const SizedBox(width: 12),
        Expanded(child: i + 1 < lists.length ? ListCard(list: lists[i + 1], mine: mine) : const SizedBox()),
      ]),
    ));
  }
  return rows;
}
