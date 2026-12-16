import 'package:flutter/material.dart';
import '../data/cached_http.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/meetup_card.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/home_parts.dart';
import '../widgets/spot_map.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';

/// Community: nur Gruppen. "Meine Gruppen" und "Empfohlen", sortiert nach
/// Freunden in der Gruppe, Nähe (Events in der Umgebung) und Aktivität.
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key, this.embedded = false});

  /// Im Community-Tab: ohne eigene Kopfzeile.
  final bool embedded;

  /// Belal 14.12.: Gruppen legt zum Start nur dale an (kein Wildwuchs).
  /// Nutzer schlagen eine Gruppe vor, dale entscheidet.
  static Future<void> create(BuildContext context) async {
    if (!await ensureSignedIn(context)) return;
    if (!context.mounted) return;
    final r = await showTextPrompt(context,
        title: 'Gruppe vorschlagen', label: 'Name', hint: 'z. B. Laufen am Fluss', secondLabel: 'Worum soll es gehen?', action: 'Vorschlagen');
    if (r == null || !context.mounted) return;
    try {
      await context.store.api.sendFeedback('idea', 'Gruppe vorschlagen: ${r.$1}${r.$2.isEmpty ? '' : ' – ${r.$2}'}');
      if (context.mounted) showLoclSnack(context, 'Danke! Wir schauen uns deinen Vorschlag an.');
    } catch (_) {
      if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  /// Empfehlungen vom Server: (Gruppen-ID, Freunde drin), schon sortiert.
  List<(String, int)>? _rec;
  bool get embedded => widget.embedded;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRec());
  }

  Future<void> _loadRec() async {
    final store = context.store;
    if (!store.signedIn) return;
    try {
      final r = await store.api.recommendedGroups(store.lat, store.lng);
      if (mounted) setState(() => _rec = r);
    } catch (_) {}
  }

  Future<void> create(BuildContext context) => GroupsScreen.create(context);

  /// Gemeinsames Interesse mit der Gruppe ("Ihr mögt beide Bouldern").
  String? _common(LoclGroup g) {
    final mine = context.store.interests;
    for (final i in groupInterests(g)) {
      if (mine.contains(i)) return i;
    }
    return null;
  }

  String _theme(LoclGroup g) => groupTheme(g);

  /// "340 Mitglieder · 3 offen · Ihr mögt beide Sauna"
  String _meta(LoclGroup g, [String? why]) {
    final n = _open(context, g).length;
    return [groupSizeText(g.memberCount), if (n > 0) '$n offen', if (why != null) why].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    // "Meine": beigetreten und selbst erstellt (eigene zuerst).
    final mine = <LoclGroup>[
      for (final g in [...store.myGroups, ...store.publicGroups])
        if (g.ownerId == store.userId) g,
      ...store.myGroups,
    ];
    final seenMine = <String>{};
    mine.retainWhere((g) => seenMine.add(g.id));
    final mineIds = mine.map((g) => g.id).toSet();
    final byId = {for (final g in store.publicGroups) g.id: g};
    final friendsIn = <String, int>{for (final r in _rec ?? const <(String, int)>[]) r.$1: r.$2};
    final ranked = [
      for (final r in _rec ?? const <(String, int)>[])
        if (byId[r.$1] != null && !mineIds.contains(r.$1)) byId[r.$1]!
    ];
    final rankedIds = ranked.map((g) => g.id).toSet();
    // Deine Interessen zuerst (gleiche Gemeinsamkeiten), dann Empfehlung vom Server.
    final rest = store.publicGroups.where((g) => !mineIds.contains(g.id) && !rankedIds.contains(g.id)).toList();
    final base = [...ranked, ...rest];
    final discover = [...base]..sort((a, b) {
        final d = store.groupScore(groupInterests(b)).compareTo(store.groupScore(groupInterests(a)));
        return d != 0 ? d : base.indexOf(a) - base.indexOf(b);
      });
    // Passende (Connections drin oder gemeinsames Interesse) zuerst.
    bool fits(LoclGroup g) => _common(g) != null || (friendsIn[g.id] ?? 0) > 0;
    discover.sort((a, b) => (fits(b) ? 1 : 0) - (fits(a) ? 1 : 0));
    String? why(LoclGroup g) {
      final fr = friendsIn[g.id] ?? 0;
      if (fr > 0) return fr == 1 ? '1 Connection drin' : '$fr Connections drin';
      final c = _common(g);
      return c == null ? null : 'Ihr mögt beide $c';
    }
    final now = store.now;
    final groupIds = store.publicGroups.map((g) => g.id).toSet();
    final groupWeek = [
      for (final m in store.allMeetups)
        if (m.groupId != null && groupIds.contains(m.groupId) && !m.isFull && m.startsAt != null && m.startsAt!.isAfter(now) && m.startsAt!.isBefore(now.add(const Duration(days: 7)))) m
    ]..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
    // Belal 17.12.: kleiner "+"-Knopf statt schwarzem "Beitreten"-Balken.
    Widget join(LoclGroup g) => RoundIconButton(
          icon: Icons.add_rounded,
          label: 'Beitreten',
          onPressed: () async {
            if (!await ensureSignedIn(context)) return;
            if (context.mounted) await context.store.toggleMember(g);
            _loadRec();
          },
        );
    Widget label(String t) => Padding(padding: const EdgeInsets.fromLTRB(0, 18, 0, 10), child: Text(t, style: LoclType.heading.copyWith(fontSize: 20)));
    final list = RefreshIndicator(
      color: LoclColors.pink,
      onRefresh: () async {
        CachedClient.fresh();
        await store.signedInChanged();
        await _loadRec();
      },
      child: ListView(padding: EdgeInsets.fromLTRB(0, embedded ? 8 : 0, 0, tabBarSpace(context)), children: [
        // Belal 14.12.: Kopf scrollt mit, fest ist nur der Mini-Kopf im Home.
        if (!embedded) const TabHeader(title: 'Community'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Belal 17.12. ("Community entschlacken"): keine Themen-Chips mehr,
            // "Deine Gruppen" als kleine runde Reihe, darunter EINE Liste
            // "Gruppen für dich" (Passt zu dir + In deiner Nähe zusammen).
            // Leere App (Belal 14.12.): ohne eigene Gruppen zuerst, was diese
            // Woche in den Gruppen läuft.
            if (mine.isEmpty && groupWeek.isNotEmpty) ...[
              label('Diese Woche in den Gruppen'),
              MeetupRow(meetups: groupWeek, padding: EdgeInsets.zero),
            ],
            if (mine.isNotEmpty) ...[
              label('Deine Gruppen'),
              SizedBox(
                height: textScaled(context, 98),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: mine.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (_, i) => _MyGroupBubble(group: mine[i], theme: _theme(mine[i])),
                ),
              ),
            ],
            label(mine.isEmpty ? 'Gruppen zum Mitmachen' : 'Gruppen für dich'),
            if (discover.isEmpty) const EmptyCard(title: 'Noch keine Gruppen in deiner Nähe'),
            for (final g in discover)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _NearGroupRow(group: g, theme: _theme(g), meta: _meta(g, why(g)), join: join(g)),
              ),
            // Belal 14.12.: "Gruppe vorschlagen" als Abbinder ganz unten,
            // seit 17.12. nur noch eine Textzeile.
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Center(
                child: Pressable(
                  onTap: () => create(context),
                  child: Text.rich(
                    TextSpan(text: 'Fehlt dir eine Gruppe? ', style: LoclType.meta.copyWith(fontSize: 14, color: LoclColors.grey), children: [
                      TextSpan(text: 'Vorschlagen', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.pink)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
    // Community = nur Gruppen (Aktivitäten stehen im Home-Feed).
    final body = Column(children: [Expanded(child: list)]);
    if (embedded) return body;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(bottom: false, child: body),
    );
  }
}

/// Offene Aktivitäten einer Gruppe, die nächste zuerst.
List<LoclMeetup> _open(BuildContext context, LoclGroup g) {
  final store = context.store;
  final now = store.now;
  return store.allMeetups
      .where((m) => m.groupId == g.id && !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1)))))
      .toList()
    ..sort((a, b) => (a.startsAt ?? DateTime(9999)).compareTo(b.startsAt ?? DateTime(9999)));
}

/// Kachel der Gruppe: Titelbild, sonst Farbe + Symbol des Themas.
class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.group, required this.theme, this.size = 48});
  final LoclGroup group;
  final String theme;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = placeColors(theme);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: size,
        height: size,
        color: bg,
        child: Stack(fit: StackFit.expand, children: [
          Icon(theme == 'other' ? DaleIcons.groups : categoryIcon(theme), color: fg, size: 24),
          if (group.coverUrl != null) NetImage(group.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
        ]),
      ),
    );
  }
}

/// "Deine Gruppen" (Belal 17.12.: entschlackt): rundes Bild mit Name
/// darunter, pinker Punkt, wenn eine Aktivität offen ist.
class _MyGroupBubble extends StatelessWidget {
  const _MyGroupBubble({required this.group, required this.theme});
  final LoclGroup group;
  final String theme;

  @override
  Widget build(BuildContext context) {
    final open = _open(context, group).isNotEmpty;
    return Pressable(
      onTap: () => LoclRoutes.group(context, group),
      child: SizedBox(
        width: 72,
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            ClipOval(child: _GroupTile(group: group, theme: theme, size: 64)),
            if (open)
              Positioned(
                right: 2,
                top: 2,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2)),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.ink)),
        ]),
      ),
    );
  }
}

/// Eine Gruppe in "Gruppen für dich": kompakte Zeile mit "+".
class _NearGroupRow extends StatelessWidget {
  const _NearGroupRow({required this.group, required this.theme, required this.meta, required this.join});
  final LoclGroup group;
  final String theme;
  final String meta;
  final Widget join;

  @override
  Widget build(BuildContext context) => Material(
        color: LoclColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: LoclColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => LoclRoutes.group(context, group),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(children: [
              _GroupTile(group: group, theme: theme, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14)),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.grey)),
                ]),
              ),
              const SizedBox(width: 8),
              join,
            ]),
          ),
        ),
      );
}
