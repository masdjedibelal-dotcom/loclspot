import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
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
  String _when = 'Jederzeit';
  bool _mine = false;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    // Nur Events (Aktivitäten stehen in der Community), nach Zeit gefiltert.
    final filtered = store.events
        .where((e) => (e.isLive(now) && _when != 'Morgen') || (e.start.isAfter(now) && fitsWhen(e.start, _when, now)))
        .where((e) => !_mine || store.isGoing(e.id) || store.isInterested(e.id))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final live = filtered.where((e) => e.isLive(now)).toList();
    final todayList = filtered.where((e) => !e.isLive(now) && store.eventsOn(now).contains(e)).toList();
    final later = filtered.where((e) => !e.isLive(now) && !store.eventsOn(now).contains(e)).toList();
    final empty = filtered.isEmpty;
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
                icon: Icons.add_rounded, label: 'Aktivität starten', background: LoclColors.pink, foreground: LoclColors.white,
                onPressed: () => startMeetupAnywhere(context),
              ),
            ]),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                children: [
                  WhenPill(value: _when, onChanged: (w) => setState(() => _when = w)),
                  const FilterDivider(),
                  SmallChip(label: 'Meine', selected: _mine, onTap: () => setState(() => _mine = !_mine)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (empty)
                  EmptyCard(
                    icon: Icons.event_outlined,
                    title: _when == 'Jederzeit' && !_mine ? 'Gerade keine Events in deiner Nähe' : 'Nichts gefunden',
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
