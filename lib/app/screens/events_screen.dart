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
import '../widgets/event_kinds.dart';
import 'lists_screen.dart' show EventTile;
import 'shell_screen.dart';

/// Alle Events (Belal 13.12.): eigene Seite wie die anderen, darunter große
/// Karten mit Ortsfoto. Belal 15.12.: eine Filterzeile wie überall (Zeit als
/// Menü, daneben feine Arten mit kleinem Bild) und chronologisch von oben
/// nach unten, nach Monaten gesammelt.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, this.pushed = false});

  /// Als eigene Seite geöffnet (nicht mehr als Tab): mit Zurück-Knopf.
  final bool pushed;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

const _months = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

/// Tag, an dem ein Event in der Zeitachse steht: Laufende (auch "Täglich
/// bis …") stehen heute, alle anderen an ihrem Starttag.
DateTime eventSortDay(LoclEvent e, DateTime now) {
  final running = e.isLive(now) || (e.isMultiDay && e.runsOn(now));
  final t = running ? now : e.start;
  return DateTime(t.year, t.month, t.day);
}

/// Chronologisch sortiert und nach Monaten gesammelt (Überschrift, Events).
/// Am selben Tag zuerst die laufenden, dann nach Uhrzeit.
List<(String, List<LoclEvent>)> eventsByMonth(List<LoclEvent> events, DateTime now, {num Function(LoclEvent)? rank}) {
  bool running(LoclEvent e) => e.isLive(now) || (e.isMultiDay && e.runsOn(now));
  final sorted = [...events]..sort((a, b) {
      final d = eventSortDay(a, now).compareTo(eventSortDay(b, now));
      if (d != 0) return d;
      final ra = running(a), rb = running(b);
      if (ra != rb) return ra ? -1 : 1;
      if (ra && rank != null) {
        final r = rank(b).compareTo(rank(a));
        if (r != 0) return r;
      }
      final t = a.start.compareTo(b.start);
      return t != 0 ? t : a.title.compareTo(b.title);
    });
  final out = <(String, List<LoclEvent>)>[];
  int? key;
  for (final e in sorted) {
    final d = eventSortDay(e, now);
    final k = d.year * 12 + d.month;
    if (k != key) {
      key = k;
      out.add(('${_months[d.month - 1]}${d.year != now.year ? ' ${d.year}' : ''}', []));
    }
    out.last.$2.add(e);
  }
  return out;
}

class _EventsScreenState extends State<EventsScreen> {
  String _when = 'Jederzeit';
  String? _kind;
  bool _mine = false;

  /// Orte sichtbarer Kacheln, deren Foto oder Name noch fehlt: einmal pro
  /// Bild gesammelt nachladen (nicht alle 300 Events auf einmal).
  final _missing = <LoclSpot>{};
  bool _flushQueued = false;

  void _want(List<LoclEvent> events) {
    final store = context.store;
    for (final e in events) {
      final s = store.spot(e.spotId);
      if (s != null && (store.coverFor(s) == null || !s.hasName)) _missing.add(s);
    }
    if (_missing.isEmpty || _flushQueued) return;
    _flushQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _flushQueued = false;
      if (!mounted) return;
      final list = _missing.toList();
      _missing.clear();
      store.ensureInfo(list);
      store.ensureCovers(list);
    });
  }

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
    // Arten nur anbieten, wenn es dazu Events gibt; die häufigsten zuerst.
    final counts = <EventKind, int>{};
    for (final e in inRange) {
      final k = EventKind.of(e);
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final kinds = counts.keys.toList()
      ..sort((a, b) {
        final c = counts[b]!.compareTo(counts[a]!);
        return c != 0 ? c : EventKind.all.indexOf(a).compareTo(EventKind.all.indexOf(b));
      });
    // "Sonstiges" nie als Filter, nur wenn es das Einzige wäre, hilft er nicht.
    kinds.remove(EventKind.sonst);
    final filtered = inRange
        .where((e) => _kind == null || EventKind.of(e).id == _kind)
        .where((e) => !_mine || store.isGoing(e.id) || store.isInterested(e.id))
        .toList();
    final months = eventsByMonth(filtered, now, rank: live.rankEvent);

    Widget card(LoclEvent e) => EventTile(event: e, onAsk: () => _ask(e), width: double.infinity, imageHeight: 110);

    // Belal 14.12.: zwei Events nebeneinander. Lazy gebaut (bis zu 300
    // Events): eine Zeile = Monats-Überschrift oder zwei Karten.
    final rows = <Widget Function()>[];
    for (final (i, m) in months.indexed) {
      rows.add(() => Padding(
            padding: EdgeInsets.fromLTRB(16, i == 0 ? 14 : 6, 16, 10),
            child: LoclSectionLabel(m.$1),
          ));
      final list = m.$2;
      for (var j = 0; j < list.length; j += 2) {
        final a = list[j], b = j + 1 < list.length ? list[j + 1] : null;
        rows.add(() {
          _want([a, if (b != null) b]);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: card(a)),
                const SizedBox(width: 10),
                Expanded(child: b != null ? card(b) : const SizedBox()),
              ]),
            ),
          );
        });
      }
    }

    Widget chip(String label, bool selected, VoidCallback onTap, {Widget? leading}) =>
        Padding(padding: const EdgeInsets.only(right: 6), child: SmallChip(label: label, selected: selected, onTap: onTap, leading: leading));

    final top = <Widget>[
      TabHeader(title: 'Events', leading: widget.pushed ? const BackButtonRound() : null, actions: [
        RoundIconButton(icon: Icons.search_rounded, label: 'Suchen', onPressed: () => LoclRoutes.search(context)),
      ]),
      // Eine Filterzeile wie überall: Zeit als Menü, dann Meine und die Arten.
      SizedBox(
        height: 36,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
          SelectPill(
            icon: DaleIcons.clock,
            label: _when,
            onTap: (b) async {
              final w = await showGlassMenu<String>(b, [
                for (final w in eventWhenFilters)
                  GlassMenuItem(w, w == 'Jederzeit' ? Icons.all_inclusive_rounded : DaleIcons.today, w, selected: w == _when),
              ]);
              if (w != null) setState(() => _when = w);
            },
          ),
          const FilterDivider(),
          chip('Meine', _mine, () => setState(() => _mine = !_mine)),
          for (final k in kinds)
            chip(k.label, _kind == k.id, () => setState(() => _kind = _kind == k.id ? null : k.id), leading: EventKindBadge(k, size: 24)),
        ]),
      ),
      if (filtered.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: EmptyCard(icon: DaleIcons.today, title: _when == 'Heute' ? 'Heute keine Events in deiner Nähe' : 'Nichts gefunden'),
        ),
    ];

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: freshThen(store.refreshNearby),
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: tabBarSpace(context) + 16),
            itemCount: top.length + rows.length,
            itemBuilder: (_, i) => i < top.length ? top[i] : rows[i - top.length](),
          ),
        ),
      ),
    );
  }
}
