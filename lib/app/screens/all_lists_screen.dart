import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';

/// System-Listen von dale (eigene Bewertung, ohne Ketten): Chip-Name, Titel,
/// Kategorie, Farbe, Symbol. Dieselben Kategorien wie die Pin-Farben.
/// Umschalter Nähe | Stadt mit klar markiertem aktivem Teil (schwarz),
/// überall gleich: Entdecken, alle Top-Listen, einzelne Liste.
class NearCityToggle extends StatelessWidget {
  const NearCityToggle({super.key, required this.near, required this.onChanged});
  final bool near;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget part(bool n, IconData icon, String label) {
      final on = near == n;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => onChanged(n),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: on ? const Color(0xFF111111) : Colors.transparent, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 15, color: on ? Colors.white : const Color(0xFF666666)),
              const SizedBox(width: 4),
              Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: on ? Colors.white : const Color(0xFF666666))),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: const Color(0xFFF0F0F0), borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        part(true, Icons.near_me_rounded, 'Nähe'),
        part(false, Icons.location_city_rounded, 'Stadt'),
      ]),
    );
  }
}

final systemLists = <(String, String, String, Color, IconData)>[
  ('Kaffee', 'Top Kaffee', 'cafe', LoclColors.sun, Icons.local_cafe_rounded),
  ('Draußen', 'Parks & Seen', 'outdoor', LoclColors.mint, Icons.park_rounded),
  ('Sport', 'Sport & Bewegung', 'sport', LoclColors.mint, Icons.fitness_center_rounded),
  ('Drinks', 'Beste Bars', 'bar', LoclColors.violet, Icons.local_bar_rounded),
  ('Essen', 'Bestes Essen', 'food', LoclColors.hotPink, Icons.restaurant_rounded),
  ('Kultur', 'Museen & Kunst', 'culture', LoclColors.sky, Icons.museum_rounded),
  ('Nachts', 'Clubs', 'nightlife', LoclColors.ink, Icons.nightlife_rounded),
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
        child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          // Kurzer Titel in einer Zeile, Umschalter rechts (Belal 13.12.).
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 14),
            child: Row(children: [
              const BackButtonRound(),
              const SizedBox(width: 10),
              Expanded(child: Text('Top-Listen', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.title.copyWith(fontSize: 26))),
              NearCityToggle(near: maxKm < 25, onChanged: (n) => setState(() => maxKm = n ? 4 : 25)),
            ]),
          ),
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
          Icon(icon, color: fg),
          const Spacer(),
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 16, color: fg)),
          Text(top.isEmpty ? 'Wird gerade gesammelt' : 'Top ${top.length}', style: LoclType.meta.copyWith(color: fg, fontSize: 12)),
        ]),
      ),
    );
  }
}

/// "Alle" bei den Listen von Leuten: alle Listen (dale und Creator), plus
/// eigene und gefolgte.
class PeopleListsScreen extends StatefulWidget {
  const PeopleListsScreen({super.key, this.mine = false});
  final bool mine;

  @override
  State<PeopleListsScreen> createState() => _PeopleListsScreenState();
}

class _PeopleListsScreenState extends State<PeopleListsScreen> {
  late String _tab = widget.mine ? 'Meine & gefolgt' : 'Neu';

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
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          const TabHeader(title: 'Listen von Leuten', leading: BackButtonRound()),
          Row(children: [
            for (final t in ['Neu', 'Meine & gefolgt'])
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
              const LoclSectionLabel('Gefolgt'),
              const SizedBox(height: 8),
              ...listGrid(followed),
            ],
          ],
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
