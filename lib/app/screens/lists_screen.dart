import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/coach.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';
import 'package:share_plus/share_plus.dart';
import '../data/live_now.dart';
import '../widgets/home_parts.dart';
import '../widgets/meetup_card.dart';
import '../widgets/spot_map.dart';
import 'all_lists_screen.dart';

/// Entdecken (Umbau 13.12.): ohne Zeitdruck, ganze Stadt, planen. Home ist
/// "jetzt und nah". Aufbau: Suche, Stimmungen (in Pin-Farben), Plan mir den
/// Tag, Diese Woche (Events), Top-Listen, Beste Orte je Stimmung, Listen von
/// Leuten. Jede Karte: "Freunde fragen" und das pinke Plus.
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key, this.pushed = false});

  /// Als eigene Seite geöffnet (nicht mehr als Tab): mit Zurück-Knopf.
  final bool pushed;

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  String _tab = 'Neu';
  String _week = 'Diese Woche';
  String _mood = 'cafe';
  double _km = 0.8;
  double get _maxKm => _km;

  // Belal 14.12.: nach einem Filter erst laden, dann einmal zeigen (nicht
  // erst alte Orte und dann springen).
  bool _topBusy = false;
  final Set<String> _topTried = {};

  Future<void> _loadTop(String cat, double km) async {
    final store = context.store;
    _topTried.add('$cat:$km');
    setState(() => _topBusy = true);
    try {
      if (km > 2) await store.loadArea(km);
      await store.ensureInfo(store.located.where((x) => x.info == null && (x.distanceKm ?? 99) <= km).take(60).toList());
      await store.loadTopList(cat, km, minKm: topMinKm(cat, km));
      final best = store.cityList(cat, n: 5, maxKm: km, minKm: topMinKm(cat, km));
      await store.ensureCovers(best).timeout(const Duration(seconds: 4), onTimeout: () {});
    } catch (_) {}
    if (mounted && _mood == cat && _km == km) setState(() => _topBusy = false);
  }


  String _coversKey = '';

  /// Titelbilder für Listen und Stadt-Listen schon vor dem Öffnen laden
  /// (erste Spots jeder Liste). Erneut, sobald neue Listen da sind.
  Future<void> _askCovers() async {
    final store = context.store;
    final lists = [...store.myLists, ...store.followedLists, ...store.forYouLists].where((l) => l.coverUrl == null).toList();
    final key = '${lists.map((l) => l.id).join(',')}|${store.located.length > 0}';
    if (key == _coversKey) return;
    _coversKey = key;
    final ids = <String>[for (final l in lists) ...l.spotIds.take(2)];
    final spots = await store.fetchSpots(ids);
    if (!mounted) return;
    final all = <LoclSpot>[
      ...spots,
      for (final c in systemLists) ...store.cityList(c.$3, maxKm: _maxKm).take(5),
    ];
    for (var i = 0; i < all.length && i < 48; i += 12) {
      store.ensureCovers(all.sublist(i, i + 12 > all.length ? all.length : i + 12));
    }
  }

  /// Events dieser Woche, gefiltert nach Heute / Wochenende / Alle.
  List<LoclEvent> _weekEvents() {
    final store = context.store;
    final now = store.now;
    bool fits(LoclEvent e) => eventInRange(e, _week, now);
    final live = LiveNow(store);
    return store.events.where(fits).toList()..sort((a, b) => live.rankEvent(b).compareTo(live.rankEvent(a)));
  }

  void _askFriends(LoclEvent e) {
    final s = context.store.spot(e.spotId);
    SharePlus.instance.share(ShareParams(text: 'Kommst du mit? ${e.title}, ${e.dayShort} ${hm(e.start)}${s != null && s.hasName ? ' · ${s.name}' : ''}'));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _askCovers();
    });
    final mineIds = store.myLists.map((l) => l.id).toSet();
    final followed = store.followedLists.where((l) => !mineIds.contains(l.id)).toList();
    final live = LiveNow(store);
    final week = _weekEvents();
    final minKm = topMinKm(_mood, _km);
    final best = store.cityList(_mood, n: 5, maxKm: _maxKm, minKm: minKm);
    if (best.length < 5 && !store.loading && !_topBusy && !_topTried.contains('$_mood:$_km')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadTop(_mood, _km);
      });
    }
    final editorial = store.forYouLists.where((l) => l.owner.username == 'dale').toList();
    final community = store.forYouLists.where((l) => l.owner.username != 'dale').toList();
    // Ortsfotos für die Events (Belal 13.12.: fehlten).
    final evSpots = [for (final e in week.take(10)) if (store.spot(e.spotId) case final sp?) sp];
    if (evSpots.any((sp) => store.coverFor(sp) == null || !sp.hasName)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        store.ensureInfo(evSpots);
        store.ensureCovers(evSpots);
      });
    }
    const pad = EdgeInsets.symmetric(horizontal: 16);
    Widget title(String t, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 12, 10),
          child: Row(children: [Expanded(child: Text(t, style: LoclType.heading.copyWith(fontSize: 20))), if (trailing != null) trailing]),
        );
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: store.signedInChanged,
          child: ListView(padding: EdgeInsets.fromLTRB(0, 0, 0, tabBarSpace(context)), children: [
            TabHeader(title: widget.pushed ? 'Listen' : 'Entdecken', leading: widget.pushed ? const BackButtonRound() : null, actions: [
              // KI-Modus als kleiner Knopf statt Banner (Belal 13.12.).
              CoachMark(
                id: 'plan_day',
                title: 'Plan mir den Tag',
                text: 'Sag, worauf du Lust hast. dale plant dir einen Tag mit Orten in deiner Nähe.',
                icon: Icons.auto_awesome_rounded,
                child: Semantics(
                button: true,
                label: 'Tag planen',
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => LoclRoutes.trip(context),
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(gradient: LoclColors.gradient, borderRadius: BorderRadius.circular(999)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.auto_awesome_rounded, size: 16, color: Colors.white),
                      const SizedBox(width: 5),
                      Text('Tag planen', style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white)),
                    ]),
                  ),
                ),
              ),
              ),
            ]),
            // Suche
            Padding(
              padding: pad,
              child: Semantics(
                button: true,
                label: 'Suchen',
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => LoclRoutes.search(context),
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(23)),
                    child: Row(children: [
                      Icon(Icons.search_rounded, color: LoclColors.grey, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Spots, Leute, Gruppen, Listen', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.text.copyWith(color: LoclColors.grey))),
                    ]),
                  ),
                ),
              ),
            ),
            // Belal 13.12.: Entdecken = Top Events, Top Spots, Empfehlungen
            // (dale), Favoriten aus der Community.
            // ------------------------------------------------ Top Events
            title('Top Events',
                trailing: AllLink(onPressed: () => LoclRoutes.events(context))),
            if (week.isEmpty && store.loading)
              const _RowSkeleton(height: 236, width: 200)
            else if (week.isEmpty)
              Padding(padding: pad, child: const EmptyLine('Gerade keine Events', icon: DaleIcons.today))
            else
              SizedBox(
                height: textScaled(context, 236),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: pad,
                  children: [
                    for (final e in week.take(10)) Padding(padding: const EdgeInsets.only(right: 10), child: EventTile(event: e, onAsk: () => _askFriends(e))),
                  ],
                ),
              ),
            // ------------------------------------------------- Top Spots
            title('Top Spots',
                trailing: ReachSelect(
                    km: _km,
                    options: topReach(_mood),
                    onChanged: (v) {
                      setState(() => _km = v);
                      _loadTop(_mood, v);
                    })),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: pad,
                children: [
                  for (final (label, _, cat, _, _) in systemLists)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _MoodChip(
                          label: label,
                          category: cat,
                          selected: _mood == cat,
                          onTap: () {
                            final km = topReach(cat).first.$1;
                            setState(() {
                              _mood = cat;
                              _km = km;
                            });
                            _loadTop(cat, km);
                          }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_topBusy || (best.isEmpty && store.loading))
              const SkeletonList(count: 3)
            else if (best.isEmpty)
              Padding(padding: pad, child: const EmptyLine('Nichts gefunden', icon: Icons.search_rounded))
            else ...[
              for (final (i, s) in best.take(5).indexed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Row(children: [
                    Expanded(
                        child: PlaceCard(
                            spot: s,
                            live: live,
                            index: i + 1,
                            nameLines: 2,
                            width: double.infinity,
                            blurb: editorialLine(s),
                            reason: reachTextFor(s.distanceKm, reachMode(topReach(_mood), _km)),
                            onTap: () => LoclRoutes.spot(context, s))),
                    const SizedBox(width: 8),
                    StartPlusButton(spot: s, size: 36, soft: true),
                  ]),
                ),
              // Deutlicher Knopf statt kleinem Link (Belal 13.12.).
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                child: LoclButton(
                  label: 'Alle Top 10 ansehen',
                  icon: Icons.arrow_forward_rounded,
                  variant: LoclButtonVariant.dark,
                  expand: true,
                  onPressed: () {
                    final l = systemLists.firstWhere((x) => x.$3 == _mood);
                    LoclRoutes.cityList(context, title: l.$2, category: l.$3, color: l.$4, maxKm: _km, minKm: topMinKm(_mood, _km));
                  },
                ),
              ),
            ],
            // ------------------------------------- Aus der Community
            // Belal 14.12.: "Empfehlungen von dale" und "Listen von Leuten" sind
            // ein Bereich; dale-Listen stehen darin vorne.
            title('Empfehlungen aus der Community',
                // Belal 14.12.: Erstellen erst auf der "Alle"-Seite.
                trailing: AllLink(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PeopleListsScreen(mine: _tab != 'Neu'))))),
            Padding(
              padding: pad,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  for (final t in ['Neu', 'Meine & gemocht'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
                    ),
                ]),
                const SizedBox(height: 14),
                if (_tab == 'Neu')
                  ...listGrid([...editorial.take(2), ...community.where((l) => !editorial.contains(l))].take(4).toList(), empty: 'Noch keine Empfehlungen')
                else if (store.myLists.isEmpty && followed.isEmpty)
                  EmptyCard(
                      icon: Icons.bookmark_border_rounded,
                      title: 'Noch keine Listen',
                      action: 'Alle Listen',
                      onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PeopleListsScreen(mine: true))))
                else
                  ...listGrid([...store.myLists, ...followed].take(4).toList()),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Lade-Platzhalter in Form einer Kartenreihe.
class _RowSkeleton extends StatelessWidget {
  const _RowSkeleton({required this.height, required this.width});
  final double height, width;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            for (var i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(right: 10), child: SkeletonBox(width: width, height: height, radius: 20))
          ],
        ),
      );
}

class _MoodChip extends StatelessWidget {
  const _MoodChip({required this.label, required this.category, required this.selected, required this.onTap});
  final String label;
  final String category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = placeColors(category);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.fromLTRB(5, 0, 14, 0),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF111111) : bg,
            borderRadius: BorderRadius.circular(19),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: selected ? bg : Colors.white.withValues(alpha: 0.7), shape: BoxShape.circle),
              child: DaleIcon(categoryIcon(category), size: 15, color: fg),
            ),
            const SizedBox(width: 7),
            Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: selected ? Colors.white : const Color(0xFF111111))),
          ]),
        ),
      ),
    );
  }
}

/// Event in "Diese Woche": Bild bzw. Farbkachel, Zeit, Titel, Ort,
/// "Freunde fragen" und das Plus (Aktivität zum Event starten).
/// Event-Karte (Top Events und Events-Seite).
class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, required this.onAsk, this.width = 220, this.imageHeight = 110});
  final double width;
  final double imageHeight;
  final LoclEvent event;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.spot(event.spotId);
    final now = store.now;
    final img = event.imageUrl ?? (s == null ? null : store.coverFor(s));
    final (bg, fg) = placeColors(s?.category ?? 'culture');
    final when = event.isLive(now) ? 'JETZT' : '${event.dayShort.toUpperCase()} ${hm(event.start)}';
    return SizedBox(
      width: width,
      child: SoftCard(
        padding: const EdgeInsets.all(8),
        radius: 22,
        onTap: () => LoclRoutes.event(context, event),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: imageHeight,
              width: double.infinity,
              child: Stack(fit: StackFit.expand, children: [
                if (img != null) NetImage(img, fit: BoxFit.cover) else Container(color: bg, child: DaleIcon(DaleIcons.today, size: 36, color: fg)),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: LoclColors.pureWhite, borderRadius: BorderRadius.circular(10)),
                    child: Text(when, style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w900, color: const Color(0xFF111111))),
                  ),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
              Text([if (s != null && s.hasName) s.name, if (s != null) s.distanceText].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Material(
                    color: LoclColors.cream,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: onAsk,
                      child: Container(
                        height: 34,
                        alignment: Alignment.center,
                        child: Text('Freunde fragen', style: LoclType.textStrong.copyWith(fontSize: 13)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'Aktivität starten',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => startMeetup(context, s, event: event),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle),
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Neue Liste anlegen und öffnen (auch vom Profil aus).
Future<void> createNewList(BuildContext context) async {
  if (!await ensureSignedIn(context)) return;
  if (!context.mounted) return;
  if (context.store.myLists.length >= 50) {
    showLoclSnack(context, 'Höchstens 50 Listen pro Person.');
    return;
  }
  final r = await showTextPrompt(context, title: 'Neue Liste', label: 'Name', hint: 'z. B. Sonntagsbrunch', action: 'Anlegen');
  if (r == null || !context.mounted) return;
  try {
    final l = await context.store.createList(r.$1);
    // Belal 14.12.: erst bearbeiten, dann veröffentlichen.
    if (context.mounted) LoclRoutes.list(context, l, draft: true);
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Die Liste konnte nicht angelegt werden.');
  }
}
