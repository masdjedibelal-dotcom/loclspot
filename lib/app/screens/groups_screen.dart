import 'package:flutter/material.dart';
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
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  /// Empfehlungen vom Server: (Gruppen-ID, Freunde drin), schon sortiert.
  List<(String, int)>? _rec;
  String _filter = 'Alle';

  /// Filter nach Gemeinsamkeiten, über Stichwörter in Name und Beschreibung.
  static const filters = <String, List<String>>{
    'Alle': [],
    'Freunde drin': [],
    'Sport': ['lauf', 'run', 'sport', 'yoga', 'fußball', 'fussball', 'rad', 'bike', 'klettern', 'bouldern', 'fitness', 'tennis', 'schwimm', 'volley'],
    'Essen & Trinken': ['kaffee', 'coffee', 'brunch', 'essen', 'food', 'wein', 'bier', 'koch', 'dinner', 'frühstück'],
    'Ausgehen': ['bar', 'party', 'club', 'feier', 'afterwork', 'nacht', 'techno', 'tanz'],
    'Kultur': ['kunst', 'museum', 'kino', 'film', 'musik', 'konzert', 'theater', 'lesen', 'buch', 'foto', 'jazz'],
    'Draußen': ['park', 'see', 'isar', 'wandern', 'natur', 'draußen', 'picknick', 'berg'],
    'Spiele': ['spiel', 'brett', 'game', 'quiz', 'schach'],
  };

  bool _matches(LoclGroup g, Map<String, int> friendsIn) {
    if (_filter == 'Alle') return true;
    if (_filter == 'Freunde drin') return (friendsIn[g.id] ?? 0) > 0;
    if (g.category != null) return g.category == _filter;
    final text = '${g.name} ${g.about ?? ''}'.toLowerCase();
    return filters[_filter]!.any(text.contains);
  }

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

  /// "340 Mitglieder · 3 Aktivitäten offen"
  String _meta(LoclGroup g) {
    final n = _open(context, g).length;
    return [membersText(g.memberCount), if (n > 0) n == 1 ? '1 Aktivität offen' : '$n Aktivitäten offen'].join(' · ');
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
        final d = store.interestScore(groupInterests(b)) - store.interestScore(groupInterests(a));
        return d != 0 ? d : base.indexOf(a) - base.indexOf(b);
      });
    final mineShown = mine.where((g) => _matches(g, friendsIn)).toList();
    final discoverShown = discover.where((g) => _matches(g, friendsIn)).toList();
    final fits = discoverShown.where((g) => _common(g) != null || (friendsIn[g.id] ?? 0) > 0).toList();
    final more = discoverShown.where((g) => !fits.contains(g)).toList();
    Widget join(LoclGroup g) => LoclButton(
          label: 'Beitreten',
          height: 32,
          variant: LoclButtonVariant.dark,
          onPressed: () async {
            if (!await ensureSignedIn(context, reason: 'Melde dich an, um beizutreten.')) return;
            if (context.mounted) await context.store.toggleMember(g);
            _loadRec();
          },
        );
    Widget label(String t) => Padding(padding: const EdgeInsets.fromLTRB(0, 18, 0, 10), child: Text(t, style: LoclType.heading.copyWith(fontSize: 20)));
    final list = RefreshIndicator(
      color: LoclColors.pink,
      onRefresh: () async {
        await store.signedInChanged();
        await _loadRec();
      },
      child: ListView(padding: EdgeInsets.fromLTRB(0, embedded ? 8 : 0, 0, tabBarSpace(context)), children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Themen-Filter (Gemeinsamkeiten).
            SizedBox(
              height: 36,
              child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                for (final f in filters.keys)
                  if (f != 'Alle')
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: SmallChip(label: f, selected: _filter == f, onTap: () => setState(() => _filter = _filter == f ? 'Alle' : f)),
                    ),
              ]),
            ),
            label('Deine Gruppen'),
            if (mine.isEmpty)
              EmptyCard(icon: Icons.groups_outlined, title: 'Noch in keiner Gruppe', action: 'Gruppe gründen', onAction: () => create(context))
            else if (mineShown.isEmpty)
              EmptyLine('Keine deiner Gruppen passt zu „$_filter“'),
            for (final g in mineShown)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: _MyGroupCard(group: g, theme: _theme(g))),
            if (fits.isNotEmpty) ...[
              label('Passt zu dir'),
              SizedBox(
                height: textScaled(context, 236),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: fits.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final g = fits[i];
                    final fr = friendsIn[g.id] ?? 0;
                    return _FitGroupCard(
                      group: g,
                      theme: _theme(g),
                      why: fr > 0 ? (fr == 1 ? '1 Freund ist drin' : '$fr Freunde sind drin') : 'Ihr mögt beide ${_common(g)}',
                      meta: _meta(g),
                      join: join(g),
                    );
                  },
                ),
              ),
            ],
            if (more.isNotEmpty || (fits.isEmpty && mineShown.isEmpty)) ...[
              label('In deiner Nähe'),
              if (more.isEmpty)
                EmptyCard(
                    title: discover.isEmpty ? 'Noch keine Gruppen in deiner Nähe' : 'Gerade keine Gruppen zu „$_filter“',
                    action: 'Gruppe gründen',
                    onAction: () => create(context)),
              for (final g in more)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _NearGroupRow(group: g, theme: _theme(g), meta: _meta(g), join: join(g)),
                ),
            ],
          ]),
        ),
      ]),
    );
    // Community = nur Gruppen (Aktivitäten stehen im Home-Feed).
    final body = Column(children: [
      if (!embedded)
        TabHeader(title: 'Community', actions: [
          RoundIconButton(
            icon: Icons.group_add_outlined,
            label: 'Gruppe gründen',
            background: LoclColors.ink,
            foreground: LoclColors.white,
            onPressed: () => create(context),
          ),
        ]),
      Expanded(child: list),
    ]);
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
          Icon(theme == 'other' ? Icons.groups_rounded : categoryIcon(theme), color: fg, size: 24),
          if (group.coverUrl != null) NetImage(group.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
        ]),
      ),
    );
  }
}

/// "Deine Gruppen" wie im Entwurf: Kachel, Name, Live-Zeile, Chat; darunter
/// in Themenfarbe die nächste Aktivität mit "Bin dabei" und dem Plus.
class _MyGroupCard extends StatelessWidget {
  const _MyGroupCard({required this.group, required this.theme});
  final LoclGroup group;
  final String theme;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final (bg, fg) = placeColors(theme);
    final soft = Color.lerp(bg, Colors.white, 0.55)!;
    final open = _open(context, group);
    final next = open.firstOrNull;
    final live = open.isEmpty
        ? (group.ownerId == store.userId ? 'Von dir · ${membersText(group.memberCount)}' : membersText(group.memberCount))
        : '${open.length == 1 ? '1 Aktivität' : '${open.length} Aktivitäten'} offen · ${membersText(group.memberCount)}';
    final joined = next != null && store.joinedMeetup(next);
    final mine = next != null && next.host.id == store.userId;
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFEAEAEA))),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => LoclRoutes.group(context, group),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(children: [
              _GroupTile(group: group, theme: theme),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
                  const SizedBox(height: 2),
                  Row(children: [
                    if (open.isNotEmpty) ...[
                      const LiveDot(color: Color(0xFFC8466E)),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(live, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                    ),
                  ]),
                ]),
              ),
              RoundIconButton(icon: Icons.chat_bubble_outline_rounded, label: 'Chat', onPressed: () => LoclRoutes.groupChat(context, group)),
            ]),
          ),
        ),
        Container(
          decoration: BoxDecoration(color: soft, border: const Border(top: BorderSide(color: Color(0xFFEAEAEA)))),
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          child: Row(children: [
            Expanded(
              child: next == null
                  ? Text('Noch nichts geplant. Starte was.', style: LoclType.textStrong.copyWith(fontSize: 13))
                  : InkWell(
                      onTap: () => showMeetup(context, next),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        // Ohne Label-Text: Symbol der Aktivität + Text, darunter Uhr/Ort als Symbole.
                        Row(children: [
                          Icon(activityIcon(next.activity ?? ''), size: 15, color: fg),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(meetupText(context, next).isEmpty ? (next.activity ?? 'Aktivität') : meetupText(context, next),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 13)),
                          ),
                        ]),
                        const SizedBox(height: 3),
                        Row(children: [
                          const Icon(Icons.schedule_rounded, size: 13, color: Color(0xFF666666)),
                          const SizedBox(width: 3),
                          Text(meetupWhen(next, store.now).replaceFirst('Um ', ''), style: LoclType.meta.copyWith(fontSize: 12, color: const Color(0xFF444444))),
                          const SizedBox(width: 8),
                          const Icon(Icons.place_rounded, size: 13, color: Color(0xFF666666)),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(meetupWhere(context, next),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, color: const Color(0xFF444444))),
                          ),
                        ]),
                      ]),
                    ),
            ),
            if (next != null && !mine) ...[
              const SizedBox(width: 8),
              Pressable(
                onTap: () => toggleJoinMeetup(context, next, joined),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(color: joined ? const Color(0xFF111111) : Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Text(joined ? 'Dabei' : 'Bin dabei', style: LoclType.textStrong.copyWith(fontSize: 12, color: joined ? Colors.white : const Color(0xFF111111))),
                ),
              ),
            ],
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Aktivität in ${group.name} starten',
              excludeSemantics: true,
              child: Pressable(
                onTap: () => startMeetupAnywhere(context, group: group),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 19),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// "Passt zu dir": große Karte mit Bild, Gemeinsamkeit und "Beitreten".
class _FitGroupCard extends StatelessWidget {
  const _FitGroupCard({required this.group, required this.theme, required this.why, required this.meta, required this.join});
  final LoclGroup group;
  final String theme;
  final String why;
  final String meta;
  final Widget join;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = placeColors(theme);
    return SizedBox(
      width: 220,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFFEAEAEA))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => LoclRoutes.group(context, group),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: 96,
              color: bg,
              child: Stack(fit: StackFit.expand, children: [
                Icon(theme == 'other' ? Icons.groups_rounded : categoryIcon(theme), color: fg, size: 38),
                if (group.coverUrl != null) NetImage(group.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14)),
                const SizedBox(height: 2),
                Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, color: const Color(0xFF444444))),
                const SizedBox(height: 2),
                Text(why, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
                const SizedBox(height: 8),
                join,
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "In deiner Nähe": kompakte Zeile.
class _NearGroupRow extends StatelessWidget {
  const _NearGroupRow({required this.group, required this.theme, required this.meta, required this.join});
  final LoclGroup group;
  final String theme;
  final String meta;
  final Widget join;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFEAEAEA))),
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
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, color: const Color(0xFF444444))),
                ]),
              ),
              const SizedBox(width: 8),
              join,
            ]),
          ),
        ),
      );
}
