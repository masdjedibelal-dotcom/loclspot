import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';
import 'package:share_plus/share_plus.dart';
import '../data/live_now.dart';
import '../widgets/home_parts.dart';
import '../widgets/meetup_card.dart';
import '../widgets/spot_map.dart';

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
  String _week = 'Heute';
  String _mood = 'cafe';
  bool _nearOnly = false;
  double get _maxKm => _nearOnly ? 4 : 25;

  /// Stimmungen = Kategorien, in denselben Farben wie die Pins.
  static const _moods = <(String, String)>[
    ('Kaffee', 'cafe'),
    ('Draußen', 'outdoor'),
    ('Sport', 'sport'),
    ('Drinks', 'bar'),
    ('Essen', 'food'),
    ('Kultur', 'culture'),
    ('Nachts', 'nightlife'),
  ];

  static final _cityLists = <(String, String, Color, IconData)>[
    ('Top Kaffee', 'cafe', LoclColors.sun, Icons.local_cafe_rounded),
    ('Bestes Essen', 'food', LoclColors.hotPink, Icons.restaurant_rounded),
    ('Beste Bars', 'bar', LoclColors.violet, Icons.local_bar_rounded),
    ('Clubs', 'nightlife', LoclColors.ink, Icons.nightlife_rounded),
    ('Parks & Seen', 'outdoor', LoclColors.mint, Icons.park_rounded),
    ('Museen & Kunst', 'culture', LoclColors.sky, Icons.museum_rounded),
  ];

  Future<void> _newList() => createNewList(context);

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
      for (final c in _cityLists) ...store.cityList(c.$2, maxKm: _maxKm).take(1),
    ];
    for (var i = 0; i < all.length && i < 48; i += 12) {
      store.ensureCovers(all.sublist(i, i + 12 > all.length ? all.length : i + 12));
    }
  }

  /// Events dieser Woche, gefiltert nach Heute / Wochenende / Alle.
  List<LoclEvent> _weekEvents() {
    final store = context.store;
    final now = store.now;
    final today = DateTime(now.year, now.month, now.day);
    bool fits(LoclEvent e) {
      if (!(e.isLive(now) || e.start.isAfter(now))) return false;
      final d = DateTime(e.start.year, e.start.month, e.start.day).difference(today).inDays;
      if (d > 7) return false;
      return switch (_week) {
        'Heute' => d <= 0,
        'Wochenende' => e.start.weekday >= DateTime.friday && d <= 6,
        _ => true,
      };
    }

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
    final best = store.cityList(_mood, n: 8, maxKm: _maxKm);
    final fromDale = store.forYouLists.where((l) => l.owner.username == 'dale').toList();
    final fromPeople = store.forYouLists.where((l) => l.owner.username != 'dale').toList();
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
            TabHeader(title: widget.pushed ? 'Listen' : 'Entdecken', leading: widget.pushed ? const BackButtonRound() : null),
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
                      Text('Orte, Listen, Events suchen', style: LoclType.text.copyWith(color: LoclColors.grey)),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Stimmungen
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: pad,
                children: [
                  for (final (label, cat) in _moods)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _MoodChip(label: label, category: cat, selected: _mood == cat, onTap: () => setState(() => _mood = cat)),
                    ),
                ],
              ),
            ),
            // Plan mir den Tag
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: SoftCard(
                color: LoclColors.lilac,
                padding: const EdgeInsets.all(14),
                onTap: () => LoclRoutes.trip(context),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(color: Color(0xFF111111), shape: BoxShape.circle),
                    child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Plan mir den Tag', style: LoclType.textStrong.copyWith(fontSize: 15, color: const Color(0xFF111111))),
                      Text('Sag, worauf du Lust hast, dale baut dir einen Plan', style: LoclType.meta.copyWith(color: const Color(0xFF444444))),
                    ]),
                  ),
                ]),
              ),
            ),
            // Diese Woche
            title('Diese Woche',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final t in ['Heute', 'Wochenende', 'Alle'])
                    Padding(padding: const EdgeInsets.only(left: 6), child: SmallChip(label: t, selected: _week == t, onTap: () => setState(() => _week = t))),
                ])),
            if (week.isEmpty)
              Padding(
                  padding: pad, child: EmptyLine(_week == 'Heute' ? 'Heute keine Events in deiner Stadt' : 'Gerade keine Events', icon: Icons.event_outlined))
            else
              SizedBox(
                height: textScaled(context, 236),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: pad,
                  children: [
                    for (final e in week.take(12)) Padding(padding: const EdgeInsets.only(right: 10), child: _WeekCard(event: e, onAsk: () => _askFriends(e))),
                  ],
                ),
              ),
            // Top-Listen (eigene Bewertung, ohne Ketten)
            title('Top-Listen',
                trailing: SmallChip(label: _nearOnly ? 'Umgebung' : 'Ganze Stadt', selected: false, onTap: () => setState(() => _nearOnly = !_nearOnly))),
            SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: pad,
                clipBehavior: Clip.none,
                itemCount: _cityLists.length + fromDale.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  if (i < fromDale.length) return SizedBox(width: 150, child: ListCard(list: fromDale[i]));
                  final (title, cat, color, icon) = _cityLists[i - fromDale.length];
                  final top = store.cityList(cat, maxKm: _maxKm);
                  final n = top.length;
                  final img = top.isEmpty ? null : store.coverFor(top.first);
                  final fg = img != null ? LoclColors.white : LoclColors.onColor(color);
                  return Pressable(
                    onTap: () => LoclRoutes.cityList(context, title: _nearOnly ? '$title in der Nähe' : title, category: cat, color: color, maxKm: _maxKm),
                    child: Container(
                      width: 150,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(22),
                        image: img == null
                            ? null
                            : DecorationImage(
                                image: NetworkImage(img),
                                fit: BoxFit.cover,
                                onError: (_, __) {},
                                colorFilter: const ColorFilter.mode(Color(0x66000000), BlendMode.darken)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(icon, color: fg),
                        const Spacer(),
                        Flexible(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 16, color: fg))),
                        Text(n == 0 ? 'Wird gerade gesammelt' : 'Top $n',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: fg, fontSize: 12)),
                      ]),
                    ),
                  );
                },
              ),
            ),
            // Beste Orte für die gewählte Stimmung
            title('Beste Orte: ${_moods.firstWhere((m) => m.$2 == _mood).$1}'),
            if (best.isEmpty)
              const Padding(padding: pad, child: EmptyLine('Wird gerade gesammelt', icon: Icons.place_outlined))
            else
              for (final s in best)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(children: [
                    Expanded(
                        child: PlaceCard(
                            spot: s,
                            live: live,
                            width: double.infinity,
                            reason: s.distanceText.isEmpty ? null : '${s.categoryLabel} · ${s.distanceText}',
                            onTap: () => LoclRoutes.spot(context, s))),
                    const SizedBox(width: 8),
                    StartPlusButton(spot: s, size: 38),
                  ]),
                ),
            // Listen von Leuten
            title('Listen von Leuten', trailing: RoundIconButton(icon: Icons.add_rounded, label: 'Neue Liste', onPressed: _newList)),
            Padding(
              padding: pad,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  for (final t in ['Neu', 'Meine & gefolgt'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
                    ),
                ]),
                const SizedBox(height: 14),
                if (_tab == 'Neu')
                  ..._grid(fromPeople, empty: 'Noch keine Listen von anderen')
                else ...[
                  if (store.myLists.isEmpty && followed.isEmpty)
                    EmptyCard(
                      icon: Icons.bookmark_border_rounded,
                      title: 'Noch keine Listen',
                      action: 'Liste anlegen',
                      onAction: _newList,
                    ),
                  if (store.myLists.isNotEmpty) ...[
                    const LoclSectionLabel('Deine Listen'),
                    const SizedBox(height: 8),
                    ..._grid(store.myLists, mine: true),
                    const SizedBox(height: 8),
                  ],
                  if (followed.isNotEmpty) ...[
                    const LoclSectionLabel('Gefolgt'),
                    const SizedBox(height: 8),
                    ..._grid(followed),
                  ],
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _grid(List<LoclList> lists, {bool mine = false, String? empty}) {
    if (lists.isEmpty && empty != null) return [EmptyLine(empty)];
    final rows = <Widget>[];
    for (var i = 0; i < lists.length; i += 2) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Expanded(child: ListCard(list: lists[i], mine: mine)),
          const SizedBox(width: 12),
          Expanded(child: i + 1 < lists.length ? ListCard(list: lists[i + 1], mine: mine) : const SizedBox()),
        ]),
      ));
    }
    return rows;
  }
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
              child: Icon(categoryIcon(category), size: 15, color: fg),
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
class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.event, required this.onAsk});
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
      width: 220,
      child: SoftCard(
        padding: const EdgeInsets.all(8),
        radius: 22,
        onTap: () => LoclRoutes.event(context, event),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 110,
              width: double.infinity,
              child: Stack(fit: StackFit.expand, children: [
                if (img != null) NetImage(img, fit: BoxFit.cover) else Container(color: bg, child: Icon(Icons.event_outlined, size: 36, color: fg)),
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
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um Listen anzulegen.')) return;
  if (!context.mounted) return;
  if (context.store.myLists.length >= 50) {
    showLoclSnack(context, 'Höchstens 50 Listen pro Person.');
    return;
  }
  final r = await showTextPrompt(context, title: 'Neue Liste', label: 'Name', hint: 'z. B. Sonntagsbrunch', action: 'Anlegen');
  if (r == null || !context.mounted) return;
  try {
    final l = await context.store.createList(r.$1);
    if (context.mounted) LoclRoutes.list(context, l);
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Die Liste konnte nicht angelegt werden.');
  }
}
