import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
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

/// "Alle" bei den Top-Listen: alle System-Listen als Kacheln.
class TopListsScreen extends StatefulWidget {
  const TopListsScreen({super.key, required this.maxKm});
  final double maxKm;

  @override
  State<TopListsScreen> createState() => _TopListsScreenState();
}

class _TopListsScreenState extends State<TopListsScreen> {
  late double maxKm = widget.maxKm;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      store.ensureCovers([for (final l in systemLists) ...store.cityList(l.$3, maxKm: maxKm).take(1)]);
    });
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 14),
            child: Row(children: [
              const BackButtonRound(),
              const SizedBox(width: 10),
              Expanded(child: Text('Top-Listen', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.title.copyWith(fontSize: 26))),
              ReachSelect(km: maxKm, onChanged: (v) async {
                setState(() => maxKm = v);
                if (v > 2) await store.loadArea(v);
                if (mounted) setState(() {});
              }),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          // Kurzer Titel in einer Zeile, Umschalter rechts (Belal 13.12.).
                    Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.95,
              children: [
                for (final (_, title, cat, color, icon) in systemLists)
                  TopListTile(key: ValueKey('$cat$maxKm'), title: title, category: cat, color: color, icon: icon, maxKm: maxKm),
              ],
            ),
          ),
        ]),
          ),
        ]),
      ),
    );
  }
}

/// Kachel einer System-Liste (Titelbild = bester Ort).
class TopListTile extends StatelessWidget {
  const TopListTile({super.key, required this.title, required this.category, required this.color, required this.icon, required this.maxKm});
  final String title;
  final String category;
  final Color color;
  final IconData icon;
  final double maxKm;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final top = store.cityList(category, maxKm: maxKm);
    final img = top.isEmpty ? null : store.coverFor(top.first);
    final fg = img != null ? LoclColors.white : LoclColors.onColor(color);
    final near = maxKm < 25;
    return Pressable(
      onTap: () => LoclRoutes.cityList(context, title: near ? '$title in der Nähe' : title, category: category, color: color, maxKm: maxKm),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(22),
          image: img == null
              ? null
              : DecorationImage(
                  image: NetworkImage(img), fit: BoxFit.cover, onError: (_, __) {}, colorFilter: const ColorFilter.mode(Color(0x66000000), BlendMode.darken)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DaleIcon(icon, color: fg),
          const Spacer(),
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 16, color: fg)),
          Text(top.isEmpty ? 'Wird gerade gesammelt' : 'Top ${top.length}', style: LoclType.meta.copyWith(color: fg, fontSize: 12)),
        ]),
      ),
    );
  }
}

/// "Alle" bei den Listen von Leuten: alle Listen (dale und Creator), plus
/// eigene und gemochte.
class PeopleListsScreen extends StatefulWidget {
  const PeopleListsScreen({super.key, this.mine = false});
  final bool mine;

  @override
  State<PeopleListsScreen> createState() => _PeopleListsScreenState();
}

class _PeopleListsScreenState extends State<PeopleListsScreen> {
  late String _tab = widget.mine ? 'Meine & gemocht' : 'Neu';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mineIds = store.myLists.map((l) => l.id).toSet();
    final followed = store.followedLists.where((l) => !mineIds.contains(l.id)).toList();
    final all = peopleLists(store.forYouLists);
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          TabHeader(
            title: 'Empfehlungen aus der Community',
            leading: const BackButtonRound(),
            actions: [AddButtonRound(label: 'Neue Liste', onPressed: () => createNewList(context))],
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
                    Row(children: [
            for (final t in ['Neu', 'Meine & gemocht'])
              Padding(padding: const EdgeInsets.only(right: 8), child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t))),
          ]),
          const SizedBox(height: 14),
          if (_tab == 'Neu')
            ...listGrid(all, empty: 'Noch keine Listen von anderen')
          else ...[
            if (store.myLists.isEmpty && followed.isEmpty) const EmptyLine('Noch keine Listen', icon: Icons.bookmark_border_rounded),
            if (store.myLists.isNotEmpty) ...[
              const LoclSectionLabel('Deine Listen'),
              const SizedBox(height: 8),
              ...listGrid(store.myLists, mine: true),
              const SizedBox(height: 8),
            ],
            if (followed.isNotEmpty) ...[
              const LoclSectionLabel('Gemocht'),
              const SizedBox(height: 8),
              ...listGrid(followed),
            ],
          ],
        ]),
          ),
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
