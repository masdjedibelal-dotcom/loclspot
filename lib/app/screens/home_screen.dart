import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import 'shell_screen.dart';

/// Home: Menschen und Momente zuerst, Orte danach.
/// 1. Storys oben: wer gerade wo gepostet hat (Person vorne, Ort darunter).
/// 2. Gerade gepostet, Wer kommt mit?, Heute los.
/// 3. Danach Highlight, Spots um dich herum und Beliebt in deiner Stadt.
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
    // Freunde zuerst, dann die frischesten Momente.
    DateTime newest(String id) => bySpot[id]!.map((m) => m.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);
    bool friends(String id) => bySpot[id]!.any((m) => store.following.contains(m.author.id));
    final momentSpotIds = bySpot.keys.where((id) => store.spot(id) != null).toList()
      ..sort((a, b) {
        final f = (friends(b) ? 1 : 0) - (friends(a) ? 1 : 0);
        return f != 0 ? f : newest(b).compareTo(newest(a));
      });
    final barSpots = momentSpotIds.map(store.spot).whereType<LoclSpot>().toList();
    // Orte, an denen Events stattfinden (Konzerthallen o. ä.), stehen bei "Heute los", nicht bei den Spots.
    final eventSpotIds = store.events.map((e) => e.spotId).toSet();
    bool isVenue(LoclSpot s) =>
        RegExp(r'Konzert|Veranstaltung|Event|Theater|Halle|Arena|Stadion|Messe', caseSensitive: false).hasMatch(s.info?.typeLabel ?? '');
    final all = store.forYou
        .where((s) => s.category != 'other' && !eventSpotIds.contains(s.id) && !isVenue(s))
        .toList();
    final spots = _cat == null ? all : all.where((s) => s.category == _cat).toList();
    final feedMoments = momentSpotIds;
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

    WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers(spots.take(12).toList()));
    final popular = store.cityTop
        .where((s) => s.hasName && !isVenue(s) && (_cat == null || s.category == _cat) && !spots.take(12).contains(s))
        .take(12).toList();

    WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers(popular));

    Widget section(List<Widget> children, {Color? color}) => Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 14),
          padding: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: color ?? LoclColors.cream,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 18, offset: const Offset(0, 6))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        );

    // Bento oben: ein großes Highlight (wo gerade am meisten los ist) + zwei kleine Kacheln.
    int heat(LoclSpot s) => (store.live[s.id] ?? 0) * 2 + (bySpot[s.id]?.length ?? 0) * 3;
    final pool = [...barSpots, ...spots.take(12)];
    pool.sort((a, b) => heat(b).compareTo(heat(a)));
    final highlight = pool.firstOrNull;
    final liveTotal = store.live.values.fold<int>(0, (a, b) => a + b);

    final todayEvents = [
      ...store.events.where((e) => e.isLive(store.now)),
      ...store.eventsOn(store.now).where((e) => !e.isLive(store.now)),
    ];
    final lastHour = store.moments.where((m) => store.now.difference(m.createdAt).inMinutes < 60).length;
    final body = <Widget>[
      const SizedBox(height: 6),
      if (liveTotal > 0 || lastHour > 0 || store.meetups.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
          child: Row(children: [
            const LiveDot(),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                [
                  'Jetzt',
                  if (liveTotal > 0) '$liveTotal ${liveTotal == 1 ? 'Person' : 'Leute'} unterwegs',
                  if (lastHour > 0) '$lastHour ${lastHour == 1 ? 'Moment' : 'Momente'} in der letzten Stunde',
                  if (store.meetups.isNotEmpty) '${store.meetups.length} ${store.meetups.length == 1 ? 'Treffen' : 'Treffen'}',
                ].join(' · '),
                style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.ink),
                maxLines: 2,
              ),
            ),
          ]),
        ),
      if (store.signedIn && store.following.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
          child: SoftCard(
            onTap: () => LoclRoutes.friends(context),
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.group_add_outlined, color: LoclColors.pink, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hol deine Leute dazu', style: LoclType.textStrong),
                  Text('Momente und Pläne von Freunden siehst du hier zuerst.', style: LoclType.meta.copyWith(fontSize: 13)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        ),
      if (feedMoments.isNotEmpty)
        section([
          title('Gerade gepostet', sub: 'Von Leuten, die gerade vor Ort sind'),
          SizedBox(
            height: 320,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: feedMoments.length.clamp(0, 12),
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final id = feedMoments[i];
                final list = bySpot[id]!;
                final m = list.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b);
                return SizedBox(
                  width: 250,
                  child: MomentCard(
                    moment: m, spot: store.spot(id)!, count: list.length, now: store.now,
                    onTap: () => LoclRoutes.moments(context, momentSpotIds, start: i),
                  ),
                );
              },
            ),
          ),
        ], color: LoclColors.white),
      if (store.meetups.isNotEmpty)
        section([
          title('Wer kommt mit?', sub: 'Leute in der Nähe suchen Begleitung'),
          SwipeCards(
            count: store.meetups.length,
            height: 190,
            itemBuilder: (_, i) => MeetupCard(meetup: store.meetups[i], width: double.infinity),
          ),
        ], color: LoclColors.lilac),
      if (todayEvents.isNotEmpty)
        section([
          title('Heute los', sub: 'Events in deiner Nähe',
              trailing: TextButton(
                onPressed: () => LoclRoutes.events(context),
                child: Text('Alle', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
              )),
          for (final e in todayEvents.take(3))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: EventCard(
                event: e, spot: store.spot(e.spotId), live: e.isLive(store.now),
                liveMoments: bySpot[e.spotId]?.length ?? 0, going: store.isGoing(e.id),
              ),
            ),
        ], color: LoclColors.white),
      if (highlight != null)
        _Bento(
          highlight: highlight,
          heat: heat(highlight),
          meetups: store.meetups.length,
          liveTotal: liveTotal,
          streak: store.streak,
        ),
      section([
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
      ]),
      if (popular.isNotEmpty)
        section([
          title('Beliebt in deiner Stadt',
              sub: store.now.month >= 5 && store.now.month <= 9 ? 'Wo gerade am meisten los ist, auch für Ausflüge' : 'Wo gerade am meisten los ist'),
          for (var i = 0; i < popular.length; i++)
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: _SpotRow(spot: popular[i], rank: i + 1)),
        ]),
      if (feedMoments.isEmpty && !store.loading)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: EmptyCard(
            icon: Icons.photo_camera_outlined,
            title: 'Noch keine Momente hier',
            text: 'Momente kann man nur vor Ort posten, sie verschwinden nach 24 Stunden. Bist du gerade unterwegs? Sei der Erste.',
            action: 'Moment posten',
            onAction: () => LoclRoutes.postMoment(context),
          ),
        ),
    ];

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 14, 6),
            child: Row(children: [
              const Expanded(child: Row(children: [DaleGlyph(size: 30), SizedBox(width: 6), DaleWordmark(size: 30)])),
              RoundIconButton(icon: Icons.search_rounded, label: 'Suchen', onPressed: () => LoclRoutes.search(context)),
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
            onTap: () => LoclRoutes.camera(context),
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
              label: bySpot[s.id]?.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b).author.firstName ?? s.name,
              sub: bySpot.containsKey(s.id) ? s.name : s.distanceText,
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
                  final author = bySpot[s.id]?.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b).author;
                  final tile = Container(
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
                  if (author == null) return tile;
                  // Die Person steht vorne: ihr Bild unten rechts auf dem Moment.
                  return Stack(clipBehavior: Clip.none, children: [
                    tile,
                    Positioned(
                      right: -6, bottom: -6,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(color: LoclColors.white, shape: BoxShape.circle),
                        child: personAvatarOf(author, size: 24),
                      ),
                    ),
                  ]);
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
  const _SpotRow({required this.spot, this.rank});
  final LoclSpot spot;
  final int? rank;
  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(10),
        onTap: () => LoclRoutes.spot(context, spot),
        child: Row(children: [
          if (rank != null)
            SizedBox(width: 28, child: Text('$rank', style: LoclType.heading.copyWith(fontSize: 18, color: LoclColors.pink))),
          Container(
            width: 52, height: 52,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: spot.mood.color, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: context.store.coverFor(spot) != null
                ? Image.network(context.store.coverFor(spot)!, width: 52, height: 52, fit: BoxFit.cover)
                : Text(spot.moodWord.characters.first, style: LoclType.heading.copyWith(color: spot.mood.onColor)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(spot.name, style: LoclType.card.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(spot.meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (context.store.isTopSpot(spot))
                Text('Top bei dale', style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w700)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded),
        ]),
      );
}

/// Bento-Raster: großes Highlight links, zwei kleine Kacheln rechts.
class _Bento extends StatelessWidget {
  const _Bento({required this.highlight, required this.heat, required this.meetups, required this.liveTotal, required this.streak});
  final LoclSpot highlight;
  final int heat;
  final int meetups;
  final int liveTotal;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final moments = store.momentsBySpot[highlight.id] ?? const <LoclMoment>[];
    final img = moments.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl).firstOrNull ?? store.coverFor(highlight);
    final live = store.live[highlight.id] ?? 0;
    Widget small({required Color color, required String big, required String label, required VoidCallback onTap, Color? fg}) => Expanded(
          child: Pressable(
            onTap: onTap,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 14, offset: const Offset(0, 5))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(big, style: LoclType.title.copyWith(fontSize: 26, color: fg ?? LoclColors.ink)),
                Text(label, maxLines: 2, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: fg ?? LoclColors.ink)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
      child: SizedBox(
        height: 236,
        child: Row(children: [
          Expanded(
            flex: 3,
            child: Pressable(
              onTap: () => LoclRoutes.spot(context, highlight),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: highlight.mood.color,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 20, offset: const Offset(0, 8))],
                ),
                child: Stack(fit: StackFit.expand, children: [
                  if (img != null) Image.network(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x00000000), Color(0xCC000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12, top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(999)),
                      child: Text(heat > 0 ? '🔥 Gerade angesagt' : '✨ Tipp für dich',
                          style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: LoclColors.ink)),
                    ),
                  ),
                  Positioned(
                    left: 14, right: 14, bottom: 14,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(highlight.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: LoclType.title.copyWith(fontSize: 22, color: Colors.white, height: 1.05)),
                      const SizedBox(height: 4),
                      Text(
                        [if (live > 0) '$live gerade hier', if (moments.isNotEmpty) '${moments.length} Momente', highlight.distanceText]
                            .where((x) => x.isNotEmpty).join(' · '),
                        style: LoclType.meta.copyWith(color: Colors.white.withValues(alpha: 0.9), fontSize: 12),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Column(children: [
              small(
                color: LoclColors.lilac,
                big: meetups > 0 ? '$meetups' : '+',
                label: meetups > 0 ? 'suchen gerade Begleitung' : 'Starte ein Treffen',
                onTap: () => LoclRoutes.map(context),
              ),
              const SizedBox(height: 10),
              small(
                color: LoclColors.ink,
                fg: Colors.white,
                big: streak > 0 ? '🔥 $streak' : '$liveTotal',
                label: streak > 0 ? 'Tage in Folge unterwegs' : 'Leute gerade unterwegs',
                onTap: () => LoclRoutes.postMoment(context),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
