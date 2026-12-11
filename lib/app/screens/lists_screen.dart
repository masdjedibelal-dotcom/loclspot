import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';

/// Listen: meine und gefolgte Listen, Listen anderer zum Entdecken, Tag planen.
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  String _tab = 'Meine & gefolgt';

  Future<void> _newList() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Listen anzulegen.')) return;
    if (!mounted) return;
    final r = await showTextPrompt(context, title: 'Neue Liste', label: 'Name', hint: 'z. B. Sonntagsbrunch', action: 'Anlegen');
    if (r == null || !mounted) return;
    try {
      final l = await context.store.createList(r.$1);
      if (mounted) LoclRoutes.list(context, l);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Die Liste konnte nicht angelegt werden.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mineIds = store.myLists.map((l) => l.id).toSet();
    final followed = store.followedLists.where((l) => !mineIds.contains(l.id)).toList();
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: store.signedInChanged,
          child: ListView(padding: EdgeInsets.fromLTRB(0, 0, 0, tabBarSpace(context)), children: [
            TabHeader(title: 'Listen', actions: [
              RoundIconButton(
                icon: Icons.add_rounded, label: 'Neue Liste', background: LoclColors.pink, foreground: LoclColors.white,
                onPressed: _newList,
              ),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SoftCard(
                  color: LoclColors.violet,
                  onTap: () => LoclRoutes.trip(context),
                  child: Row(children: [
                    const Icon(Icons.auto_awesome_rounded, color: LoclColors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Tag planen', style: LoclType.card.copyWith(color: LoclColors.white, fontSize: 17)),
                        Text('Ein Plan aus Spots in deiner Nähe, als Liste speicherbar.',
                            style: LoclType.meta.copyWith(color: LoclColors.white.withValues(alpha: 0.9))),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: LoclColors.white),
                  ]),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  for (final t in ['Meine & gefolgt', 'Für dich'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
                    ),
                ]),
                const SizedBox(height: 14),
                if (_tab == 'Für dich') ..._grid(store.forYouLists, empty: 'Noch keine Listen von anderen. Leg die erste an und teile sie.')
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
