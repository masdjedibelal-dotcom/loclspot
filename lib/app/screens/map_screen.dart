import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/spot_map.dart';

/// Karte mit Suche, Filtern und dem Sheet „In deiner Nähe“.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _query = TextEditingController();
  final Set<String> _filters = {};

  static const _filterDefs = [
    ('Jetzt offen', null),
    ('Kaffee', LoclMood.coffee),
    ('Freunde waren hier', null),
    ('Abends', LoclMood.evening),
    ('Draußen', LoclMood.nature),
  ];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<LoclSpot> _apply(List<LoclSpot> all) {
    final q = _query.text.trim().toLowerCase();
    return all.where((s) {
      if (q.isNotEmpty && !('${s.name} ${s.category} ${s.area}'.toLowerCase().contains(q))) return false;
      if (_filters.contains('Freunde waren hier') && s.friendNotes.isEmpty) return false;
      if (_filters.contains('Jetzt offen') && (s.openText ?? '').toLowerCase().contains('geschlossen')) return false;
      final moods = _filterDefs.where((f) => f.$2 != null && _filters.contains(f.$1)).map((f) => f.$2).toSet();
      if (moods.isNotEmpty && !moods.contains(s.mood)) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final spots = _apply(context.store.nearby);
    final top = MediaQuery.paddingOf(context).top;
    return Stack(children: [
      Positioned.fill(child: SpotMap(spots: spots, onSpotTap: (s) => LoclRoutes.spot(context, s.id))),
      Positioned(
        left: 14, right: 14, top: top + 8,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 54,
            padding: const EdgeInsets.only(left: 18, right: 6),
            decoration: BoxDecoration(
              color: LoclColors.white,
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [BoxShadow(color: Color(0x1F1B1230), blurRadius: 22, offset: Offset(0, 8))],
            ),
            child: Row(children: [
              const Icon(Icons.search_rounded, color: LoclColors.ink),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _query,
                  onChanged: (_) => setState(() {}),
                  style: LoclType.text,
                  decoration: InputDecoration.collapsed(
                    hintText: 'Ruhiges Café zum Arbeiten …',
                    hintStyle: LoclType.text.copyWith(color: LoclColors.grey),
                  ),
                ),
              ),
              RoundIconButton(
                icon: Icons.auto_awesome_rounded, label: 'KI fragen',
                background: LoclColors.violet, foreground: LoclColors.white,
                onPressed: () => LoclRoutes.trip(context),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (label, mood) in _filterDefs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LoclChip(
                      label: label,
                      color: mood?.color,
                      selected: _filters.contains(label),
                      onTap: () => setState(() => _filters.contains(label) ? _filters.remove(label) : _filters.add(label)),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
      DraggableScrollableSheet(
        initialChildSize: 0.42,
        minChildSize: 0.16,
        maxChildSize: 0.9,
        builder: (context, scroll) => Container(
          decoration: const BoxDecoration(
            color: LoclColors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: [BoxShadow(color: Color(0x1A1B1230), blurRadius: 28, offset: Offset(0, -8))],
          ),
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.only(top: 10, bottom: 120),
            children: [
              Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: LoclColors.line, borderRadius: BorderRadius.circular(3)))),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  const Expanded(child: Text('In deiner Nähe', style: LoclType.heading)),
                  Text('${spots.length} Spots', style: LoclType.label),
                ]),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 216,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  itemCount: spots.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final s = spots[i];
                    final note = s.friendNotes.firstOrNull;
                    return LoclSpotCard(
                      name: s.name, meta: s.meta, mood: s.mood, moodWord: s.moodWord, imageUrl: s.imageUrl,
                      friend: note == null ? null : personAvatar(note.friend),
                      friendText: s.friendLine,
                      onTap: () => LoclRoutes.spot(context, s.id),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ]);
  }
}
