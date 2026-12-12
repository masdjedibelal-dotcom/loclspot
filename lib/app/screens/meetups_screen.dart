import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';

/// Alle Gesuche ("Leute finden") mit Filtern: Umkreis und Aktivität.
class MeetupsScreen extends StatelessWidget {
  const MeetupsScreen({super.key, this.spot});

  /// Nur Aktivitäten an diesem Ort; "+" startet eine hier.
  final LoclSpot? spot;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        appBar: loclAppBar(spot == null ? 'Aktivitäten' : 'Aktivitäten hier', background: LoclColors.cream, actions: [
          AddButtonRound(label: 'Aktivität starten', onPressed: () => spot == null ? startMeetupAnywhere(context) : startMeetup(context, spot)),
        ]),
        body: MeetupsList(spot: spot),
      );
}

/// Liste aller Gesuche mit Filter-Chips (auch als Tab in Community).
class MeetupsList extends StatefulWidget {
  const MeetupsList({super.key, this.padding = const EdgeInsets.fromLTRB(14, 0, 14, 24), this.spot});
  final EdgeInsets padding;
  final LoclSpot? spot;
  @override
  State<MeetupsList> createState() => _MeetupsListState();
}

class _MeetupsListState extends State<MeetupsList> {
  String _area = 'Nähe';
  String? _activity;

  static const _areas = {'Nähe': 3.0, 'Stadt': 30.0, 'Überall': 99999.0};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.store.loadMeetups());
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = LiveNow(store);
    final max = _areas[_area]!;
    final all = (store.allMeetups.isEmpty ? store.meetups : store.allMeetups).where((m) {
      if (_activity != null && m.activity != _activity) return false;
      if (widget.spot != null) return m.spotId == widget.spot!.id;
      final d = store.meetupDistance(m);
      if (m.host.id == store.userId) return true;
      if (d == null) return _area != 'Nähe' || store.myGroups.any((g) => g.id == m.groupId);
      return d <= max;
    }).toList()
      // Gemeinsames Ranking: Freunde > Andrang > Nähe > Frische > Interessen.
      ..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    final acts = {for (final m in store.allMeetups) if (m.activity != null) m.activity!}.toList()..sort();
    return RefreshIndicator(
      color: LoclColors.pink,
      onRefresh: store.loadMeetups,
      child: ListView(padding: widget.padding, children: [
        // Eine Filterzeile: Umkreis als Auswahl-Pille, danach die Aktivitäten.
        SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            Builder(
              builder: (b) => GestureDetector(
                onTap: () async {
                  final a = await showGlassMenu<String>(b, [
                    for (final a in _areas.keys)
                      GlassMenuItem(a, a == 'Nähe' ? Icons.near_me_outlined : a == 'Stadt' ? Icons.location_city_rounded : Icons.public_rounded, a == 'Nähe' ? 'In der Nähe (3 km)' : a == 'Stadt' ? 'Ganze Stadt' : 'Überall', selected: a == _area),
                  ]);
                  if (a != null) setState(() => _area = a);
                },
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: LoclColors.ink, borderRadius: BorderRadius.circular(16)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.near_me_rounded, size: 15, color: LoclColors.white),
                    const SizedBox(width: 5),
                    Text(_area == 'Nähe' ? 'In der Nähe' : _area == 'Stadt' ? 'Stadt' : 'Überall',
                        style: LoclType.textStrong.copyWith(fontSize: 13, color: LoclColors.white)),
                    Icon(Icons.expand_more_rounded, size: 18, color: LoclColors.white),
                  ]),
                ),
              ),
            ),
            Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), color: LoclColors.line),
            for (final a in acts)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _SmallChip(label: a, selected: _activity == a, onTap: () => setState(() => _activity = _activity == a ? null : a)),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        if (all.isEmpty)
          EmptyCard(
            title: 'Gerade keine Aktivitäten hier',
            text: widget.spot != null
                ? 'Starte die erste hier, z. B. auf ein Bier oder eine Runde Tischtennis.'
                : _area == 'Nähe' ? 'Schau in der ganzen Stadt oder starte selbst was.' : 'Starte selbst was, z. B. Tennis, Laufen oder ein Konzert.',
            action: 'Aktivität starten',
            onAction: () => widget.spot == null ? startMeetupAnywhere(context) : startMeetup(context, widget.spot),
          ),
        for (final m in all) Padding(padding: const EdgeInsets.only(bottom: 10), child: MeetupCard(meetup: m, width: null)),
      ]),
    );
  }
}

class _SmallChip extends StatelessWidget {
  const _SmallChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? LoclColors.pink : LoclColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? LoclColors.pink : LoclColors.line),
          ),
          child: Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: selected ? LoclColors.pureWhite : LoclColors.ink)),
        ),
      );
}
