import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/activity_list.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';

/// Glocke (Umbau 13.12.): "Deine Pläne" (eigene und zugesagte Aktivitäten,
/// Events mit Zusage, nach Tagen) und "Mitteilungen". Das Postfach hat nur
/// noch Chats. Der Handy-Kalender wird nur beschrieben, nie gelesen.
class BellScreen extends StatefulWidget {
  const BellScreen({super.key, this.notifications = false});
  final bool notifications;
  @override
  State<BellScreen> createState() => _BellScreenState();
}

class _BellScreenState extends State<BellScreen> {
  late bool _notes = widget.notifications;

  @override
  Widget build(BuildContext context) {
    final newAct = context.store.newActivity;
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar(_notes ? 'Mitteilungen' : 'Deine Pläne'),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            LoclChip(label: 'Deine Pläne', height: 34, selected: !_notes, onTap: () => setState(() => _notes = false)),
            const SizedBox(width: 8),
            LoclChip(
              label: newAct > 0 && !_notes ? 'Mitteilungen · $newAct' : 'Mitteilungen',
              height: 34,
              selected: _notes,
              onTap: () => setState(() => _notes = true),
            ),
          ]),
        ),
        Expanded(child: _notes ? const ActivityList() : const PlansList()),
      ]),
    );
  }
}

/// Ein Plan: Aktivität oder Event mit Zeit.
class _Plan {
  _Plan(this.item, this.time);
  final Object item;
  final DateTime? time;
}

/// Meine Pläne nach Tagen: Heute, Morgen, Wochentag, "Zeit offen".
class PlansList extends StatelessWidget {
  const PlansList({super.key});

  static const _days = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];

  static List<Object> plansOf(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final list = <_Plan>[
      for (final m in store.allMeetups)
        if (store.joinedMeetup(m) && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 3))))) _Plan(m, m.startsAt),
      for (final e in store.events)
        if (store.isGoing(e.id) && (e.isLive(now) || e.start.isAfter(now))) _Plan(e, e.start),
    ]..sort((a, b) => (a.time ?? DateTime(9999)).compareTo(b.time ?? DateTime(9999)));
    return [for (final p in list) p.item];
  }

  String _day(DateTime? t, DateTime now) {
    if (t == null) return 'Zeit offen';
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day).difference(today).inDays;
    if (d <= 0) return 'Heute';
    if (d == 1) return 'Morgen';
    if (d < 7) return _days[t.weekday - 1];
    return '${t.day}.${t.month}.';
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final plans = plansOf(context);
    if (plans.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        EmptyCard(icon: Icons.event_available_outlined, title: 'Noch keine Pläne', action: 'Was starten', onAction: () => startMeetupAnywhere(context)),
      ]);
    }
    final children = <Widget>[];
    String? last;
    for (final x in plans) {
      final t = x is LoclMeetup ? x.startsAt : (x as LoclEvent).start;
      final d = _day(t, now);
      if (d != last) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(d, style: LoclType.heading.copyWith(fontSize: 18)),
        ));
        last = d;
      }
      children.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: _PlanRow(item: x)));
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: children);
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.item});
  final Object item;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final x = item;
    final String title;
    final String sub;
    final DateTime? start;
    final DateTime? end;
    final String? where;
    if (x is LoclMeetup) {
      title = x.host.id == store.userId ? '${x.activity ?? 'Aktivität'} · du hast gestartet' : (x.activity ?? 'Aktivität');
      final n = x.joiners.length;
      sub = '${meetupWhenWhere(context, x)}${n > 0 ? ' · $n dabei' : ''}';
      start = x.startsAt;
      end = start?.add(const Duration(hours: 2));
      where = meetupWhere(context, x);
    } else {
      final e = x as LoclEvent;
      final s = store.spot(e.spotId);
      title = e.title;
      sub = [hm(e.start), if (s != null && s.hasName) s.name].join(' · ');
      start = e.start;
      end = e.end ?? e.start.add(const Duration(hours: 2));
      where = s?.hasName == true ? s!.name : null;
    }
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      onTap: () => x is LoclMeetup ? showMeetup(context, x) : LoclRoutes.event(context, x as LoclEvent),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: x is LoclMeetup ? activityColor(x.activity) : LoclColors.lilac, borderRadius: BorderRadius.circular(14)),
          child: Icon(x is LoclMeetup && x.activity != null ? activityIcon(x.activity!) : Icons.event_outlined, color: const Color(0xFF111111)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
          ]),
        ),
        if (start != null)
          IconButton(
            tooltip: 'In den Kalender',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => addToCalendar(context, title: title, start: start!, end: end!, where: where),
          ),
      ]),
    );
  }
}

/// Plan in den Handy-Kalender schreiben (nur schreiben, nie lesen).
Future<void> addToCalendar(BuildContext context, {required String title, required DateTime start, required DateTime end, String? where}) async {
  try {
    await Add2Calendar.addEvent2Cal(Event(title: title, startDate: start, endDate: end, location: where, description: 'Geplant mit dale'));
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Der Kalender lässt sich gerade nicht öffnen.');
  }
}
