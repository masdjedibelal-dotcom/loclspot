import 'dart:async';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'common.dart';
import 'invite.dart';
import 'meetup_card.dart';

/// Belal 14.12.: Im Chat lassen sich auch Events und Aktivitäten/Gesuche
/// teilen. Sie stecken wie Spot-Einladungen als unsichtbare Markierung am
/// Ende der Nachricht: "Text\n⟦item:event|<id>⟧" bzw. "⟦item:meetup|<id>⟧".
final _itemMarker = RegExp(r'\n?⟦item:(event|meetup)\|([^⟧]+)⟧');

String itemMarker(String kind, String id) => '\n⟦item:$kind|$id⟧';

/// (Text ohne Markierung, Art, ID) oder null.
(String, String, String)? parseItem(String body) {
  final m = _itemMarker.firstMatch(body);
  if (m == null) return null;
  return (body.replaceFirst(_itemMarker, '').trim(), m.group(1)!, m.group(2)!);
}

/// Vorschau-Text für Postfach und Zitate.
String? plainItem(String body) {
  final p = parseItem(body);
  if (p == null) return null;
  final label = p.$2 == 'event' ? 'Event geteilt' : 'Aktivität vorgeschlagen';
  return '$label${p.$1.isEmpty ? '' : ': ${p.$1}'}';
}

/// Was im Chat geteilt wird: fertiger Nachrichtentext (mit Markierung).
typedef ChatShare = String;

// ---------------------------------------------------------------------------
// Spots oder Events teilen
// ---------------------------------------------------------------------------

/// Gemischte Liste aus Spots und Events, mit Suche.
Future<ChatShare?> pickSpotOrEvent(BuildContext context) => showGlassSheet<ChatShare>(
      context,
      builder: (_) => const _SpotOrEventSheet(),
    );

class _SpotOrEventSheet extends StatefulWidget {
  const _SpotOrEventSheet();
  @override
  State<_SpotOrEventSheet> createState() => _SpotOrEventSheetState();
}

class _SpotOrEventSheetState extends State<_SpotOrEventSheet> {
  final _search = TextEditingController();
  List<LoclSpot>? _results;
  String _q = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _query(String q) {
    setState(() => _q = q.trim().toLowerCase());
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() => _results = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await context.store.search(q.trim());
        if (mounted) setState(() => _results = r);
      } catch (_) {
        if (mounted) setState(() => _results = []);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final spots = (_results ?? store.nearby.where((s) => s.hasName).take(20).toList());
    final events = [
      for (final e in store.events)
        if ((e.end ?? e.start.add(const Duration(hours: 3))).isAfter(now) &&
            (_q.length < 2 ||
                e.title.toLowerCase().contains(_q) ||
                (store.spot(e.spotId)?.name.toLowerCase().contains(_q) ?? false)))
          e,
    ]..sort((a, b) => a.start.compareTo(b.start));
    // Gemischt: abwechselnd Spot und Event, damit beides oben sichtbar ist.
    final rows = <Widget>[];
    final ev = events.take(20).toList();
    for (var i = 0; i < spots.length || i < ev.length; i++) {
      if (i < spots.length) rows.add(_spotRow(spots[i]));
      if (i < ev.length) rows.add(_eventRow(ev[i]));
    }
    final h = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: h * 0.72,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Spots oder Events teilen', style: LoclType.pageTitle),
            const SizedBox(height: 10),
            TextField(
              controller: _search,
              onChanged: _query,
              textInputAction: TextInputAction.search,
              decoration: loclInput('Suchen', hint: 'Spot oder Event').copyWith(prefixIcon: const Icon(Icons.search_rounded)),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: rows.isEmpty
                  ? const EmptyCenter('Nichts gefunden', icon: Icons.search_off_rounded)
                  : ListView(children: rows),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _thumb(String? url, Widget fallback) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 46, height: 46,
          child: url != null ? NetImage(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback) : fallback,
        ),
      );

  Widget _spotRow(LoclSpot s) => ListTile(
        contentPadding: EdgeInsets.zero,
        onTap: () => Navigator.pop(context, spotMarker(s.id, share: true).trim()),
        leading: _thumb(context.store.coverFor(s), SpotFallback(s)),
        title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
        subtitle: Text(['Spot', s.categoryLabel, if (s.distanceText.isNotEmpty) s.distanceText].join(' · '),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
      );

  Widget _eventRow(LoclEvent e) {
    final store = context.store;
    final spot = store.spot(e.spotId);
    final img = e.imageUrl ?? (spot == null ? null : store.coverFor(spot));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => Navigator.pop(context, itemMarker('event', e.id).trim()),
      leading: _thumb(img, Container(color: LoclColors.butter, child: Icon(DaleIcons.today, color: LoclColors.ink))),
      title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
      subtitle: Text(['Event', e.isMultiDay ? e.timeTextOn(store.now) : whenText(e.start, store.now), if (spot != null && spot.hasName) spot.name].join(' · '),
          maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
    );
  }
}

// ---------------------------------------------------------------------------
// Aktivität vorschlagen
// ---------------------------------------------------------------------------

/// Oben laufende Aktivitäten und Gesuche, bei denen noch Leute fehlen;
/// darunter "Neuen Spot vorschlagen" (bisheriger Weg mit Uhrzeit).
Future<ChatShare?> pickActivityForChat(BuildContext context) async {
  final r = await showGlassSheet<Object>(context, builder: (_) => const _ActivitySheet());
  if (r == null || !context.mounted) return null;
  if (r is String) return r;
  // Neuer Vorschlag an einem Spot.
  final s = await pickSpotForChat(context, withTime: true);
  if (s == null) return null;
  return '${s.$3}${spotMarker(s.$1.id, at: s.$2)}'.trim();
}

class _ActivitySheet extends StatelessWidget {
  const _ActivitySheet();

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    bool open(LoclMeetup m) =>
        !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))));
    final acts = [for (final m in store.allMeetups) if (open(m)) m]
      ..sort((a, b) => (a.startsAt ?? now.add(const Duration(days: 30))).compareTo(b.startsAt ?? now.add(const Duration(days: 30))));
    final ges = [for (final m in store.gesuche) if (open(m)) m];
    final h = MediaQuery.sizeOf(context).height;
    return SizedBox(
      height: h * 0.72,
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        Text('Aktivität vorschlagen', style: LoclType.pageTitle),
        const SizedBox(height: 12),
        LoclButton(
          label: 'Neue Aktivität an einem Spot vorschlagen',
          icon: Icons.add_rounded,
          variant: LoclButtonVariant.soft,
          onPressed: () => Navigator.pop(context, 0),
        ),
        if (ges.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Leute gesucht', style: LoclType.meta.copyWith(fontWeight: FontWeight.w800)),
          for (final m in ges.take(15)) _row(context, m),
        ],
        if (acts.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Gerade aktiv', style: LoclType.meta.copyWith(fontWeight: FontWeight.w800)),
          for (final m in acts.take(25)) _row(context, m),
        ],
      ]),
    );
  }

  Widget _row(BuildContext context, LoclMeetup m) {
    final c = activityColor(m.activity);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => Navigator.pop(context, itemMarker('meetup', m.id).trim()),
      leading: Container(
        width: 46, height: 46,
        decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
        child: Icon(activityIcon(m.activity ?? ''), color: c),
      ),
      title: Text(m.isGesuch ? (m.note ?? m.headline) : m.headline, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
      subtitle: Text(meetupWhenWhere(context, m), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
    );
  }
}

// ---------------------------------------------------------------------------
// Blase im Chat
// ---------------------------------------------------------------------------

/// Karte für ein geteiltes Event oder eine vorgeschlagene Aktivität.
class ItemBubble extends StatelessWidget {
  const ItemBubble({super.key, required this.body});
  final String body;

  @override
  Widget build(BuildContext context) {
    final p = parseItem(body)!;
    final store = context.store;
    String title = p.$2 == 'event' ? 'Event' : 'Aktivität';
    String sub = 'Nicht mehr verfügbar';
    String? img;
    IconData icon = p.$2 == 'event' ? DaleIcons.today : Icons.groups_rounded;
    VoidCallback? open;
    if (p.$2 == 'event') {
      LoclEvent? e;
      for (final x in store.events) {
        if (x.id == p.$3) { e = x; break; }
      }
      if (e != null) {
        final ev = e;
        final spot = store.spot(ev.spotId);
        title = ev.title;
        sub = [ev.isMultiDay ? ev.timeTextOn(store.now) : whenText(ev.start, store.now), if (spot != null && spot.hasName) spot.name].join(' · ');
        img = ev.imageUrl ?? (spot == null ? null : store.coverFor(spot));
        open = () => LoclRoutes.event(context, ev);
      }
    } else {
      LoclMeetup? m;
      for (final x in [...store.allMeetups, ...store.gesuche]) {
        if (x.id == p.$3) { m = x; break; }
      }
      if (m != null) {
        final mm = m;
        title = mm.isGesuch ? (mm.note ?? mm.headline) : mm.headline;
        sub = meetupWhenWhere(context, mm);
        icon = activityIcon(mm.activity ?? '');
        open = () => showMeetup(context, mm);
      }
    }
    return GestureDetector(
      onTap: open,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p.$2 == 'event' ? 'EVENT' : 'AKTIVITÄT',
            style: LoclType.meta.copyWith(fontSize: 10.5, fontWeight: FontWeight.w800, color: LoclColors.pink)),
        const SizedBox(height: 6),
        Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 44, height: 44,
              child: img != null
                  ? NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(icon, color: LoclColors.ink))
                  : Container(color: LoclColors.ink.withValues(alpha: 0.06), child: Icon(icon, color: LoclColors.ink)),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
            ]),
          ),
        ]),
        if (p.$1.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(p.$1, style: LoclType.text.copyWith(color: LoclColors.ink, fontSize: 15)),
        ],
      ]),
    );
  }
}
