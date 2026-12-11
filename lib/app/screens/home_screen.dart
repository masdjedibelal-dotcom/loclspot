import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import 'shell_screen.dart';

/// Home, klar getrennt:
/// 1. Storys oben: nur Spots, an denen gerade jemand gepostet hat.
/// 2. Spots um dich herum: vorgefiltert nach Kategorie.
/// 3. Gerade gepostet: die Momente als großer Feed.
/// 4. Alle Spots in der Nähe als Liste (gleicher Filter).
/// Events gibt es nur im Events-Tab.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Kategorien für den Filter. `null` = alle.
const homeCategories = <(String?, String)>[
  (null, 'Alle'),
  ('food', 'Essen'),
  ('cafe', 'Kaffee'),
  ('bar', 'Drinks'),
  ('outdoor', 'Draußen'),
  ('culture', 'Kultur'),
  ('nightlife', 'Nachts'),
];

class _HomeScreenState extends State<HomeScreen> {
  String? _cat;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final bySpot = store.momentsBySpot;
    final momentSpotIds = bySpot.keys.where((id) => store.spot(id) != null).toList();
    final barSpots = momentSpotIds.map(store.spot).whereType<LoclSpot>().toList();
    // Orte, an denen Events stattfinden (Konzerthallen o. ä.), gehören in den Events-Tab.
    final eventSpotIds = store.events.map((e) => e.spotId).toSet();
    final all = store.forYou.where((s) => s.category != 'other' && !eventSpotIds.contains(s.id)).toList();
    final spots = _cat == null ? all : all.where((s) => s.category == _cat).toList();
    final feedMoments = <LoclMoment>[
      for (final id in momentSpotIds)
        if (_cat == null || store.spot(id)!.category == _cat) bySpot[id]!.first,
    ];
    final cats = homeCategories.where((c) => c.$1 == null || all.any((s) => s.category == c.$1)).toList();

    Widget title(String t, {String? sub, Widget? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 12, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: LoclType.heading.copyWith(fontSize: 22)),
                if (sub != null) Text(sub, style: LoclType.meta.copyWith(fontSize: 13)),
              ]),
            ),
            if (trailing != null) trailing,
          ]),
        );

    final body = <Widget>[
      title('Spots um dich herum',
          sub: store.hasLocation ? 'Die besten Orte gerade in deiner Nähe' : 'Standort aus, wir zeigen dir München',
          trailing: TextButton(
            onPressed: () => LoclRoutes.map(context),
            child: Text('Karte', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
          )),
      SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: cats.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => LoclChip(
            label: cats[i].$2,
            selected: _cat == cats[i].$1,
            color: LoclColors.pink,
            onTap: () => setState(() => _cat = cats[i].$1),
          ),
        ),
      ),
      const SizedBox(height: 12),
      if (store.loading && all.isEmpty)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: LoclColors.pink)))
      else if (store.error != null && all.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: EmptyCard(title: 'Keine Verbindung', text: store.error!, action: 'Nochmal', onAction: store.load, icon: Icons.wifi_off_rounded),
        )
      else if (spots.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Text('Hier gibt es in der Nähe noch nichts aus dieser Kategorie.', style: LoclType.meta),
        )
      else ...[
        SpotCarousel(spots: spots.take(12).toList()),
        const Padding(padding: EdgeInsets.fromLTRB(18, 8, 18, 0), child: GoogleAttribution()),
      ],
      if (store.meetups.isNotEmpty) ...[
        title('Wer kommt mit?', sub: 'Leute in der Nähe suchen Begleitung'),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: store.meetups.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => MeetupCard(meetup: store.meetups[i]),
          ),
        ),
      ],
      title('Gerade gepostet', sub: 'Momente von Leuten vor Ort, 24 Stunden sichtbar'),
      if (feedMoments.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: EmptyCard(
            icon: Icons.photo_camera_outlined,
            title: 'Noch keine Momente hier',
            text: 'Momente kann man nur vor Ort posten, sie verschwinden nach 24 Stunden. Bist du gerade unterwegs? Sei der Erste.',
            action: 'Moment posten',
            onAction: () => LoclRoutes.postMoment(context),
          ),
        )
      else
        for (final m in feedMoments)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: MomentCard(
              moment: m, spot: store.spot(m.spotId)!, count: bySpot[m.spotId]!.length, now: store.now,
              onTap: () => LoclRoutes.moments(context, momentSpotIds, start: momentSpotIds.indexOf(m.spotId)),
            ),
          ),
      if (spots.length > 12) ...[
        title('Mehr in der Nähe', sub: _cat == null ? 'Alle Kategorien' : cats.firstWhere((c) => c.$1 == _cat).$2),
        for (final s in spots.skip(12).take(15))
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: _SpotRow(spot: s)),
      ],
    ];

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 14, 6),
            child: Row(children: [
              const Expanded(child: Align(alignment: Alignment.centerLeft, child: DaleWordmark(size: 30))),
              RoundIconButton(icon: Icons.search_rounded, label: 'Suchen', onPressed: () => LoclRoutes.search(context)),
              const SizedBox(width: 8),
              RoundIconButton(icon: Icons.map_outlined, label: 'Karte', onPressed: () => LoclRoutes.map(context)),
              const SizedBox(width: 8),
              RoundIconButton(
                icon: Icons.chat_bubble_outline_rounded, label: 'Nachrichten',
                onPressed: () async {
                  if (!await ensureSignedIn(context, reason: 'Melde dich an, um Nachrichten zu sehen.')) return;
                  if (context.mounted) LoclRoutes.inbox(context);
                },
              ),
            ]),
          ),
          _MomentsBar(spots: barSpots, bySpot: bySpot, momentSpotIds: momentSpotIds),
          Expanded(
            child: RefreshIndicator(
              color: LoclColors.pink,
              onRefresh: store.refreshNearby,
              child: ListView(
                padding: EdgeInsets.only(bottom: tabBarSpace(context)),
                children: body,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _MomentsBar extends StatelessWidget {
  const _MomentsBar({required this.spots, required this.bySpot, required this.momentSpotIds});
  final List<LoclSpot> spots;
  final Map<String, List<LoclMoment>> bySpot;
  final List<String> momentSpotIds;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          _BarItem(
            label: 'Du bist hier',
            sub: 'Posten',
            onTap: () => LoclRoutes.postMoment(context),
            child: Container(
              width: 62, height: 62,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: LoclColors.line, width: 2.5),
              ),
              child: const Icon(Icons.photo_camera_outlined, color: LoclColors.pink, size: 26),
            ),
          ),
          for (final s in spots)
            _BarItem(
              label: s.name,
              sub: s.distanceText,
              onTap: bySpot.containsKey(s.id)
                  ? () => LoclRoutes.moments(context, momentSpotIds, start: momentSpotIds.indexOf(s.id))
                  : () => LoclRoutes.spot(context, s),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: bySpot.containsKey(s.id) ? LoclColors.pink : LoclColors.line, width: 3),
                ),
                child: Builder(builder: (_) {
                  final url = bySpot[s.id]?.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl!).firstOrNull;
                  return Container(
                    width: 52, height: 52,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(color: s.mood.color, borderRadius: BorderRadius.circular(18)),
                    alignment: Alignment.bottomCenter,
                    padding: url == null ? const EdgeInsets.only(bottom: 4) : EdgeInsets.zero,
                    child: url != null
                        ? Image.network(url, width: 52, height: 52, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox())
                        : Text(s.moodWord, maxLines: 1, overflow: TextOverflow.clip,
                            style: LoclType.card.copyWith(fontSize: 12, color: s.mood.onColor)),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({required this.label, required this.sub, required this.child, required this.onTap});
  final String label;
  final String sub;
  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: 74,
            child: Column(children: [
              child,
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
              Text(sub, maxLines: 1, style: LoclType.meta.copyWith(fontSize: 11)),
            ]),
          ),
        ),
      );
}

class _SpotRow extends StatelessWidget {
  const _SpotRow({required this.spot});
  final LoclSpot spot;
  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(10),
        onTap: () => LoclRoutes.spot(context, spot),
        child: Row(children: [
          Container(
            width: 52, height: 52,
            decoration: BoxDecoration(color: spot.mood.color, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: Text(spot.moodWord.characters.first, style: LoclType.heading.copyWith(color: spot.mood.onColor)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(spot.name, style: LoclType.card.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(spot.meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded),
        ]),
      );
}
