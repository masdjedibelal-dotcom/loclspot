import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/assistant_button.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';

/// Entdecken: automatische Stadt-Listen pro Kategorie, eigene und gefolgte
/// Listen, Listen anderer und der Assistent "Tag planen".
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key, this.pushed = false});

  /// Als eigene Seite geöffnet (nicht mehr als Tab): mit Zurück-Knopf.
  final bool pushed;

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  String _tab = 'Neu';
  bool _nearOnly = false;
  double get _maxKm => _nearOnly ? 4 : 25;

  static final _cityLists = <(String, String, Color, IconData)>[
    ('Top Kaffee', 'cafe', LoclColors.sun, Icons.local_cafe_rounded),
    ('Bestes Essen', 'food', LoclColors.hotPink, Icons.restaurant_rounded),
    ('Beste Bars', 'bar', LoclColors.violet, Icons.local_bar_rounded),
    ('Clubs', 'nightlife', LoclColors.ink, Icons.nightlife_rounded),
    ('Parks & Seen', 'outdoor', LoclColors.mint, Icons.park_rounded),
    ('Museen & Kunst', 'culture', LoclColors.sky, Icons.museum_rounded),
  ];

  Future<void> _newList() => createNewList(context);

  bool _coversAsked = false;

  /// Titelbilder für Listen und Stadt-Listen einmal nachladen (erste Spots).
  void _askCovers() {
    if (_coversAsked) return;
    _coversAsked = true;
    final store = context.store;
    final spots = <LoclSpot>[];
    for (final l in [...store.daleLists, ...store.myLists, ...store.followedLists, ...store.forYouLists]) {
      for (final id in l.spotIds.take(2)) {
        final s = store.spot(id);
        if (s != null) spots.add(s);
      }
    }
    for (final c in _cityLists) {
      spots.addAll(store.cityList(c.$2, maxKm: _maxKm).take(1));
    }
    // Redaktions-Listen haben kein eigenes Titelbild: erste Spots nachladen, dann Fotos holen.
    final missing = [for (final l in store.daleLists) if (l.coverUrl == null && l.spotIds.isNotEmpty && store.spot(l.spotIds.first) == null) l.spotIds.first];
    if (missing.isNotEmpty) {
      store.fetchSpots(missing).then((got) { if (mounted && got.isNotEmpty) store.ensureCovers(got); });
    }
    final all = spots.take(36).toList();
    for (var i = 0; i < all.length; i += 12) {
      store.ensureCovers(all.sublist(i, i + 12 > all.length ? all.length : i + 12));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _askCovers(); });
    final mineIds = store.myLists.map((l) => l.id).toSet();
    final followed = store.followedLists.where((l) => !mineIds.contains(l.id)).toList();
    return Scaffold(
      backgroundColor: LoclColors.white,
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: widget.pushed ? 0 : tabBarSpace(context) - 80),
        child: const AssistantButton(),
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: store.signedInChanged,
          child: ListView(padding: EdgeInsets.fromLTRB(0, 0, 0, tabBarSpace(context)), children: [
            TabHeader(title: widget.pushed ? 'Listen' : 'Ideen', leading: widget.pushed ? const BackButtonRound() : null, actions: [
              RoundIconButton(
                icon: Icons.add_rounded, label: 'Neue Liste', background: LoclColors.pink, foreground: LoclColors.white,
                onPressed: _newList,
              ),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (!widget.pushed && store.daleLists.isNotEmpty) ...[
                  const LoclSectionLabel('Von dale'),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 150,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      itemCount: store.daleLists.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => SizedBox(width: 170, child: ListCard(list: store.daleLists[i])),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                if (!widget.pushed) ...[
                  const LoclSectionLabel('Beliebt in deiner Stadt'),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 132,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      itemCount: _cityLists.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final (title, cat, color, icon) = _cityLists[i];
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
                                      image: NetworkImage(img), fit: BoxFit.cover, onError: (_, __) {},
                                      colorFilter: const ColorFilter.mode(Color(0x66000000), BlendMode.darken)),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Icon(icon, color: fg),
                              const Spacer(),
                              Flexible(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 16, color: fg))),
                              Text(n == 0 ? 'Wird gerade gesammelt' : 'Top $n', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: fg, fontSize: 12)),
                            ]),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                Row(children: [
                  for (final t in ['Neu', 'Meine & gefolgt'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
                    ),
                ]),
                const SizedBox(height: 14),
                if (_tab == 'Neu') ..._grid(store.forYouLists, empty: 'Noch keine Listen von anderen. Leg die erste an und teile sie.')
                else ...[
                  if (store.myLists.isEmpty && followed.isEmpty)
                    EmptyCard(
                      icon: Icons.bookmark_border_rounded,
                      title: 'Noch keine Listen',
                      text: 'Sammle Spots in Listen, z. B. „Bester Kaffee“ oder „Mit Besuch“. Oder folge Listen von anderen.',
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
    if (lists.isEmpty && empty != null) return [Text(empty, style: LoclType.meta)];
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
