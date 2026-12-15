import '../data/share_track.dart';
import 'package:flutter/material.dart';
import '../data/cached_http.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/cards.dart' show TabHeader;
import '../widgets/common.dart';
import 'lists_screen.dart' show EventTile;
import 'shell_screen.dart';

/// Alle Events (Belal 13.12.): eigene Seite wie die anderen, oben Zeitraum
/// und Art als Filter, darunter große Karten mit Ortsfoto.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, this.pushed = false});

  /// Als eigene Seite geöffnet (nicht mehr als Tab): mit Zurück-Knopf.
  final bool pushed;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  String _when = 'Diese Woche';
  String? _kind;
  bool _mine = false;

  void _ask(LoclEvent e) {
    final s = context.store.spot(e.spotId);
    SharePlus.instance.shareAs('event', ShareParams(text: 'Kommst du mit? ${e.title}, ${e.whenOn(DateTime.now())}${s != null && s.hasName ? ' · ${s.name}' : ''}'));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final live = LiveNow.of(store);
    final inRange = store.events.where((e) => eventInRange(e, _when, now)).toList();
    // Arten nur anbieten, wenn es dazu Events gibt.
    final kinds = <String, String>{
      for (final e in inRange)
        if (e.category != null && e.categoryLabel != null) e.category!: e.categoryLabel!,
    };
    final filtered = inRange
        .where((e) => _kind == null || e.category == _kind)
        .where((e) => !_mine || store.isGoing(e.id) || store.isInterested(e.id))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    bool running(LoclEvent e) => e.isLive(now) || (e.isMultiDay && e.runsOn(now));
    final nowList = filtered.where(running).toList()..sort((a, b) => live.rankEvent(b).compareTo(live.rankEvent(a)));
    final later = filtered.where((e) => !running(e)).toList();

    // Ortsfotos und Namen der Event-Orte nachladen.
    final spots = [for (final e in filtered.take(24)) if (store.spot(e.spotId) case final s?) s];
    if (spots.any((s) => store.coverFor(s) == null || !s.hasName)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        store.ensureInfo(spots);
        store.ensureCovers(spots.take(12).toList());
        store.ensureCovers(spots.skip(12).toList());
      });
    }

    Widget card(LoclEvent e) => EventTile(event: e, onAsk: () => _ask(e), width: double.infinity, imageHeight: 110);

    // Belal 14.12.: zwei Events nebeneinander.
    List<Widget> grid(List<LoclEvent> list) => [
          for (var i = 0; i < list.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: card(list[i])),
                  const SizedBox(width: 10),
                  Expanded(child: i + 1 < list.length ? card(list[i + 1]) : const SizedBox()),
                ]),
              ),
            ),
        ];

    Widget chip(String label, bool selected, VoidCallback onTap) =>
        Padding(padding: const EdgeInsets.only(right: 6), child: SmallChip(label: label, selected: selected, onTap: onTap));

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: freshThen(store.refreshNearby),
          child: ListView(padding: EdgeInsets.only(bottom: tabBarSpace(context) + 16), children: [
            TabHeader(title: 'Events', leading: widget.pushed ? const BackButtonRound() : null, actions: [
              RoundIconButton(icon: Icons.search_rounded, label: 'Suchen', onPressed: () => LoclRoutes.search(context)),
            ]),
            // Zeitraum
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                for (final t in eventRanges) chip(t, _when == t, () => setState(() => _when = t)),
                const FilterDivider(),
                chip('Meine', _mine, () => setState(() => _mine = !_mine)),
              ]),
            ),
            // Art (Konzert, Party, Markt …)
            if (kinds.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), children: [
                  chip('Alle Arten', _kind == null, () => setState(() => _kind = null)),
                  for (final k in kinds.entries) chip(k.value, _kind == k.key, () => setState(() => _kind = _kind == k.key ? null : k.key)),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (filtered.isEmpty)
                  EmptyCard(icon: DaleIcons.today, title: _when == 'Heute' ? 'Heute keine Events in deiner Nähe' : 'Nichts gefunden'),
                if (nowList.isNotEmpty) ...[
                  const LoclSectionLabel('Läuft gerade'),
                  const SizedBox(height: 10),
                  ...grid(nowList),
                ],
                if (later.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  const LoclSectionLabel('Demnächst'),
                  const SizedBox(height: 10),
                  ...grid(later),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
