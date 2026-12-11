import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

/// Home: oben Momente in der Nähe, darunter was gerade los ist.
/// Suche und Karte liegen oben rechts.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final bySpot = store.momentsBySpot;
    final momentSpotIds = bySpot.keys.where((id) => store.spot(id) != null).toList();
    final feedMoments = <LoclMoment>[for (final id in momentSpotIds) bySpot[id]!.first];
    final spots = store.forYou;
    final barSpots = [
      ...momentSpotIds.map(store.spot).whereType<LoclSpot>(),
      ...spots.where((s) => !bySpot.containsKey(s.id)).take(8),
    ];
    final liveEvents = store.events.where((e) => e.isLive(store.now)).toList();

    final feed = <Widget>[];
    void addMoment(LoclMoment m) {
      final s = store.spot(m.spotId)!;
      feed.add(MomentCard(
        moment: m, spot: s, count: bySpot[s.id]!.length, now: store.now,
        onTap: () => LoclRoutes.moments(context, momentSpotIds, start: momentSpotIds.indexOf(s.id)),
      ));
    }

    if (feedMoments.isNotEmpty) addMoment(feedMoments.first);
    if (feedMoments.isEmpty)
      feed.add(EmptyCard(
        icon: Icons.photo_camera_outlined,
        title: 'Noch keine Momente in deiner Nähe',
        text: 'Momente kann man nur vor Ort posten, sie verschwinden nach 24 Stunden. Bist du gerade unterwegs? Sei der Erste.',
        action: 'Moment posten',
        onAction: () => LoclRoutes.postMoment(context),
      ));
    if (spots.isNotEmpty) feed.add(_SpotsBlock(spots: spots.take(12).toList()));
    for (final e in liveEvents.take(2)) {
      feed.add(EventCard(event: e, spot: store.spot(e.spotId), live: true, liveMoments: bySpot[e.spotId]?.length ?? 0, going: store.isGoing(e.id)));
    }
    for (final m in feedMoments.skip(1)) {
      addMoment(m);
    }
    if (spots.length > 12) {
      feed.add(Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
        child: Text('Mehr in der Nähe', style: LoclType.heading.copyWith(fontSize: 20)),
      ));
      for (final s in spots.skip(12).take(10)) {
        feed.add(_SpotRow(spot: s));
      }
    }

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
                padding: EdgeInsets.fromLTRB(12, 4, 12, tabBarSpace(context)),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 4, 6, 12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(child: Text('Gerade los in deiner Nähe', style: LoclType.heading.copyWith(fontSize: 22))),
                      if (!store.hasLocation)
                        Text('Standort aus', style: LoclType.meta.copyWith(fontSize: 13)),
                    ]),
                  ),
                  if (store.loading && spots.isEmpty)
                    const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: LoclColors.pink)))
                  else if (store.error != null && spots.isEmpty)
                    EmptyCard(title: 'Keine Verbindung', text: store.error!, action: 'Nochmal', onAction: store.load, icon: Icons.wifi_off_rounded)
                  else
                    for (final w in feed) Padding(padding: const EdgeInsets.only(bottom: 14), child: w),
                ],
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
                child: Container(
                  width: 52, height: 52,
                  decoration: BoxDecoration(color: s.mood.color, borderRadius: BorderRadius.circular(18)),
                  alignment: Alignment.bottomCenter,
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(s.moodWord, maxLines: 1, overflow: TextOverflow.clip,
                      style: LoclType.card.copyWith(fontSize: 12, color: s.mood.onColor)),
                ),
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

class _SpotsBlock extends StatelessWidget {
  const _SpotsBlock({required this.spots});
  final List<LoclSpot> spots;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(children: [
              Expanded(child: Text('Für dich in der Nähe', style: LoclType.card.copyWith(fontSize: 19))),
              TextButton(
                onPressed: () => LoclRoutes.map(context),
                child: Text('Auf der Karte', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 13)),
              ),
            ]),
          ),
          SpotCarousel(spots: spots),
          const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: GoogleAttribution()),
        ]),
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
