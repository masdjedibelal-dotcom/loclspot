import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

/// Events in der Nähe: heute, am Wochenende, meine Gruppen, zugesagt.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, this.pushed = false});

  /// Als eigene Seite geöffnet (nicht mehr als Tab): mit Zurück-Knopf.
  final bool pushed;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  String _filter = 'Alle';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final today = DateTime(now.year, now.month, now.day);
    bool weekend(LoclEvent e) {
      final d = DateTime(e.start.year, e.start.month, e.start.day);
      final diff = d.difference(today).inDays;
      return diff >= 0 && diff < 8 && (e.start.weekday >= 5);
    }

    final myGroupIds = store.myGroups.map((g) => g.id).toSet();
    final all = store.events;
    final filtered = switch (_filter) {
      'Heute' => all.where((e) => store.eventsOn(now).contains(e) || e.isLive(now)).toList(),
      'Wochenende' => all.where(weekend).toList(),
      'Meine Gruppen' => all.where((e) => e.groupId != null && myGroupIds.contains(e.groupId)).toList(),
      'Zugesagt' => all.where((e) => store.isGoing(e.id)).toList(),
      _ => all,
    };
    final live = filtered.where((e) => e.isLive(now)).toList();
    final todayList = filtered.where((e) => !e.isLive(now) && store.eventsOn(now).contains(e)).toList();
    final later = filtered.where((e) => !e.isLive(now) && !store.eventsOn(now).contains(e)).toList();
    final bySpot = store.momentsBySpot;

    Widget card(LoclEvent e) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: EventCard(
            event: e, spot: store.spot(e.spotId), live: e.isLive(now),
            liveMoments: bySpot[e.spotId]?.length ?? 0, going: store.isGoing(e.id),
          ),
        );

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: store.refreshNearby,
          child: ListView(padding: EdgeInsets.only(bottom: tabBarSpace(context)), children: [
            TabHeader(title: 'Events', leading: widget.pushed ? const BackButtonRound() : null, actions: [
              RoundIconButton(icon: Icons.search_rounded, label: 'Suchen', onPressed: () => LoclRoutes.search(context)),
              RoundIconButton(
                icon: Icons.add_rounded, label: 'Event erstellen', background: LoclColors.pink, foreground: LoclColors.white,
                onPressed: () {
                  showLoclSnack(context, 'Such dir einen Spot aus und tipp auf „Event planen“.');
                  LoclRoutes.search(context);
                },
              ),
            ]),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                children: [
                  for (final f in ['Alle', 'Heute', 'Wochenende', 'Meine Gruppen', 'Zugesagt'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: LoclChip(label: f, selected: _filter == f, onTap: () => setState(() => _filter = f)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (filtered.isEmpty)
                  EmptyCard(
                    icon: Icons.event_outlined,
                    title: 'Noch keine Events hier',
                    text: 'Events gehören immer zu einem Spot. Such dir einen Ort aus und plan was, allein oder mit deiner Gruppe.',
                    action: 'Spot suchen',
                    onAction: () => LoclRoutes.search(context),
                  ),
                if (live.isNotEmpty) ...[
                  const LoclSectionLabel('Läuft gerade'),
                  const SizedBox(height: 8),
                  for (final e in live) card(e),
                ],
                if (todayList.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const LoclSectionLabel('Heute in deiner Nähe'),
                  const SizedBox(height: 8),
                  for (final e in todayList) card(e),
                ],
                if (later.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const LoclSectionLabel('Demnächst'),
                  const SizedBox(height: 8),
                  for (final e in later) card(e),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
