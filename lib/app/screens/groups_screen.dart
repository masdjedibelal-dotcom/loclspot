import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';

/// Gruppen: meine Gruppen und Gruppen zum Entdecken.
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key, this.embedded = false});

  /// Im Community-Tab: ohne eigene Kopfzeile.
  final bool embedded;

  static Future<void> create(BuildContext context) async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um eine Gruppe zu gründen.')) return;
    if (!context.mounted) return;
    final r = await showTextPrompt(context,
        title: 'Neue Gruppe', label: 'Name', hint: 'z. B. Laufen am Isarufer', secondLabel: 'Worum geht es? (optional)', action: 'Gruppe gründen');
    if (r == null || !context.mounted) return;
    try {
      final g = await context.store.createGroup(r.$1, about: r.$2.isEmpty ? null : r.$2);
      if (context.mounted) LoclRoutes.group(context, g);
    } catch (_) {
      if (context.mounted) showLoclSnack(context, 'Die Gruppe konnte nicht angelegt werden.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mine = store.myGroups;
    final mineIds = mine.map((g) => g.id).toSet();
    final discover = store.publicGroups.where((g) => !mineIds.contains(g.id)).toList();
    final upcoming = store.events.where((e) => e.groupId != null && mineIds.contains(e.groupId)).take(3).toList();
    final list = RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: store.signedInChanged,
          child: ListView(padding: EdgeInsets.fromLTRB(0, embedded ? 8 : 0, 0, tabBarSpace(context)), children: [
            if (!embedded) TabHeader(title: 'Gruppen', actions: [
              RoundIconButton(
                icon: Icons.add_rounded, label: 'Gruppe gründen', background: LoclColors.pink, foreground: LoclColors.white,
                onPressed: () => create(context),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Leute mit denselben Plänen. Gruppen treffen sich an echten Spots.', style: LoclType.text),
                const SizedBox(height: 16),
                if (upcoming.isNotEmpty) ...[
                  const LoclSectionLabel('Als Nächstes in deinen Gruppen'),
                  const SizedBox(height: 8),
                  for (final e in upcoming)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: EventCard(event: e, spot: store.spot(e.spotId), going: store.isGoing(e.id), live: e.isLive(store.now)),
                    ),
                  const SizedBox(height: 8),
                ],
                const LoclSectionLabel('Deine Gruppen'),
                const SizedBox(height: 8),
                if (mine.isEmpty)
                  EmptyCard(
                    icon: Icons.groups_outlined,
                    title: 'Noch in keiner Gruppe',
                    text: 'Tritt einer Gruppe bei oder gründe deine eigene, z. B. für Laufen, Brettspiele oder Feierabend.',
                    action: 'Gruppe gründen',
                    onAction: () => create(context),
                  ),
                for (final g in mine) Padding(padding: const EdgeInsets.only(bottom: 10), child: GroupRow(group: g)),
                const SizedBox(height: 14),
                const LoclSectionLabel('Entdecken'),
                const SizedBox(height: 8),
                if (discover.isEmpty)
                  Text('Noch keine weiteren Gruppen. Sei die erste Person, die eine gründet.', style: LoclType.meta),
                for (final g in discover)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GroupRow(
                      group: g,
                      trailing: LoclButton(
                        label: 'Beitreten', variant: LoclButtonVariant.soft,
                        onPressed: () async {
                          if (!await ensureSignedIn(context, reason: 'Melde dich an, um beizutreten.')) return;
                          if (context.mounted) await context.store.toggleMember(g);
                        },
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
        );
    if (embedded) return list;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(bottom: false, child: list),
    );
  }
}
