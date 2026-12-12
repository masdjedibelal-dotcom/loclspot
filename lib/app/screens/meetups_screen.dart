import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';

/// Alle Gesuche ("Leute finden") mit Filtern: Umkreis und Aktivität.
class MeetupsScreen extends StatelessWidget {
  const MeetupsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        appBar: AppBar(
          backgroundColor: LoclColors.cream,
          surfaceTintColor: LoclColors.cream,
          leading: IconButton(tooltip: 'Zurück', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).maybePop()),
          title: Text('Aktivitäten', style: LoclType.textStrong.copyWith(fontSize: 18)),
          actions: [
            TextButton(
              onPressed: () => startMeetupAnywhere(context),
              child: Text('+ Neu', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 15)),
            ),
          ],
        ),
        body: const MeetupsList(),
      );
}

/// Liste aller Gesuche mit Filter-Chips (auch als Tab in Community).
class MeetupsList extends StatefulWidget {
  const MeetupsList({super.key, this.padding = const EdgeInsets.fromLTRB(14, 0, 14, 24)});
  final EdgeInsets padding;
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
    final max = _areas[_area]!;
    final all = (store.allMeetups.isEmpty ? store.meetups : store.allMeetups).where((m) {
      if (_activity != null && m.activity != _activity) return false;
      final d = store.meetupDistance(m);
      if (m.host.id == store.userId) return true;
      if (d == null) return _area != 'Nähe' || store.myGroups.any((g) => g.id == m.groupId);
      return d <= max;
    }).toList()
      ..sort((a, b) {
        // Passt zu meinen Interessen zuerst, dann nach Entfernung.
        final d = store.interestScore(meetupInterests(b)) - store.interestScore(meetupInterests(a));
        if (d != 0) return d;
        return (store.meetupDistance(a) ?? 50).compareTo(store.meetupDistance(b) ?? 50);
      });
    final acts = {for (final m in store.allMeetups) if (m.activity != null) m.activity!}.toList()..sort();
    return RefreshIndicator(
      color: LoclColors.pink,
      onRefresh: store.loadMeetups,
      child: ListView(padding: widget.padding, children: [
        // Eine Filterzeile: Umkreis als Auswahl-Pille, danach die Aktivitäten.
        SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            PopupMenuButton<String>(
              initialValue: _area,
              onSelected: (a) => setState(() => _area = a),
              position: PopupMenuPosition.under,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              itemBuilder: (_) => [
                for (final a in _areas.keys)
                  PopupMenuItem(value: a, child: Text(a == 'Nähe' ? 'In der Nähe (3 km)' : a == 'Stadt' ? 'Ganze Stadt' : 'Überall')),
              ],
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
            text: _area == 'Nähe' ? 'Schau in der ganzen Stadt oder starte selbst was.' : 'Starte selbst was, z. B. Tennis, Laufen oder ein Konzert.',
            action: 'Aktivität starten',
            onAction: () => startMeetupAnywhere(context),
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
