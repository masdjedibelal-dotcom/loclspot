import 'package:flutter/material.dart';
import '../data/cached_http.dart';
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
  String _when = 'Jederzeit';

  static const _areas = {'Nähe': 3.0, 'Stadt': 30.0, 'Überall': 99999.0};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.store.loadMeetups());
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = LiveNow.of(store);
    final max = _areas[_area]!;
    final all = (store.allMeetups.isEmpty ? store.meetups : store.allMeetups).where((m) {
      if (_activity != null && m.activity != _activity) return false;
      if (!fitsWhen(m.startsAt, _when, store.now)) return false;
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
      onRefresh: freshThen(store.loadMeetups),
      // 15.12.: Karten erst bauen, wenn sie ins Bild kommen (bis 80 Aktivitäten).
      child: ListView.builder(
        padding: widget.padding,
        itemCount: 1 + (all.length + 1) ~/ 2,
        itemBuilder: (context, row) {
          if (row > 0) {
            final i = (row - 1) * 2;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: MeetupTile(meetup: all[i])),
                  const SizedBox(width: 10),
                  Expanded(child: i + 1 < all.length ? MeetupTile(meetup: all[i + 1]) : const SizedBox()),
                ]),
              ),
            );
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Eine Filterzeile: Umkreis als Auswahl-Pille, danach die Aktivitäten.
        SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            SelectPill(
              icon: DaleIcons.near,
              label: _area == 'Nähe' ? 'In der Nähe' : _area == 'Stadt' ? 'Stadt' : 'Überall',
              onTap: (b) async {
                final a = await showGlassMenu<String>(b, [
                  for (final a in _areas.keys)
                    GlassMenuItem(a, a == 'Nähe' ? Icons.near_me_outlined : a == 'Stadt' ? Icons.location_city_rounded : Icons.public_rounded, a == 'Nähe' ? 'In der Nähe (3 km)' : a == 'Stadt' ? 'Ganze Stadt' : 'Überall', selected: a == _area),
                ]);
                if (a != null) setState(() => _area = a);
              },
            ),
            const SizedBox(width: 6),
            WhenPill(value: _when, onChanged: (w) => setState(() => _when = w)),
            const FilterDivider(),
            for (final a in acts)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SmallChip(label: a, selected: _activity == a, onTap: () => setState(() => _activity = _activity == a ? null : a)),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        if (all.isEmpty)
          EmptyCard(
            title: widget.spot != null ? 'Gerade keine Aktivitäten hier' : 'Gerade keine Aktivitäten in deiner Nähe',
            action: 'Aktivität starten',
            onAction: () => widget.spot == null ? startMeetupAnywhere(context) : startMeetup(context, widget.spot),
          ),
        // Belal 14.12.: zwei Aktivitäten nebeneinander wie im Home (Zeilen oben im Builder).
          ]);
        },
      ),
    );
  }
}
