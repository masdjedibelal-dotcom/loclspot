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
    bool sameDay(DateTime a) => a.year == now.year && a.month == now.month && a.day == now.day;
    // Aktivität "läuft", wenn sie vor bis zu 2 h begonnen hat oder in der nächsten Stunde startet.
    bool meetupLive(LoclMeetup m) {
      final t = m.startsAt;
      if (t == null) return false;
      final d = t.difference(now).inMinutes;
      return d > -120 && d <= 60;
    }

    bool eventOk(LoclEvent e) => switch (_filter) {
          'Läuft jetzt' => e.isLive(now),
          'Heute' => store.eventsOn(now).contains(e) || e.isLive(now),
          'Wochenende' => weekend(e),
          'Meine Gruppen' => e.groupId != null && myGroupIds.contains(e.groupId),
          'Meine' => store.isGoing(e.id) || store.isInterested(e.id),
          _ => true,
        };
    bool meetupOk(LoclMeetup m) => switch (_filter) {
          'Läuft jetzt' => meetupLive(m),
          'Heute' => m.startsAt != null && sameDay(m.startsAt!),
          'Wochenende' => m.startsAt != null && m.startsAt!.difference(today).inDays < 8 && m.startsAt!.weekday >= 5,
          'Meine Gruppen' => m.groupId != null && myGroupIds.contains(m.groupId),
          'Meine' => store.joinedMeetup(m) || store.interestedMeetup(m),
          _ => true,
        };

    final filtered = store.events.where(eventOk).toList();
    final meetups = store.meetups.where(meetupOk).toList();
    final live = filtered.where((e) => e.isLive(now)).toList();
    final todayList = filtered.where((e) => !e.isLive(now) && store.eventsOn(now).contains(e)).toList();
    final later = filtered.where((e) => !e.isLive(now) && !store.eventsOn(now).contains(e)).toList();
    final liveM = meetups.where(meetupLive).toList();
    final todayM = meetups.where((m) => !meetupLive(m) && m.startsAt != null && sameDay(m.startsAt!)).toList();
    final laterM = meetups.where((m) => !meetupLive(m) && (m.startsAt == null || !sameDay(m.startsAt!))).toList();
    final empty = filtered.isEmpty && meetups.isEmpty;
    final bySpot = store.momentsBySpot;

    Widget card(LoclEvent e) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: EventCard(
            event: e, spot: store.spot(e.spotId), live: e.isLive(now),
            liveMoments: bySpot[e.spotId]?.length ?? 0, going: store.isGoing(e.id),
          ),
        );

    Widget mcard(LoclMeetup m) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: MeetupCard(meetup: m, width: null),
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
                  for (final f in ['Alle', 'Läuft jetzt', 'Heute', 'Wochenende', 'Meine', 'Meine Gruppen'])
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
                if (empty && _filter == 'Läuft jetzt')
                  EmptyCard(
                    icon: Icons.schedule_rounded,
                    title: 'Gerade läuft nichts',
                    text: 'Starte selbst was. Leute in der Nähe sehen es sofort.',
                    action: 'Aktivität starten',
                    onAction: () => startMeetupAnywhere(context),
                  )
                else if (empty)
                  EmptyCard(
                    icon: Icons.event_outlined,
                    title: 'Noch keine Events hier',
                    text: 'Events gehören immer zu einem Spot. Such dir einen Ort aus und plan was, allein oder mit deiner Gruppe.',
                    action: 'Spot suchen',
                    onAction: () => LoclRoutes.search(context),
                  ),
                if (live.isNotEmpty || liveM.isNotEmpty) ...[
                  const LoclSectionLabel('Läuft gerade'),
                  const SizedBox(height: 8),
                  for (final e in live) card(e),
                  for (final m in liveM) mcard(m),
                ],
                if (todayList.isNotEmpty || todayM.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const LoclSectionLabel('Heute in deiner Nähe'),
                  const SizedBox(height: 8),
                  for (final e in todayList) card(e),
                  for (final m in todayM) mcard(m),
                ],
                if (later.isNotEmpty || laterM.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const LoclSectionLabel('Demnächst'),
                  const SizedBox(height: 8),
                  for (final e in later) card(e),
                  for (final m in laterM) mcard(m),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
