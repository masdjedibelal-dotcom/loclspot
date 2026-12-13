import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/meetup_card.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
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

  /// Nächste Aktivität der Gruppe als Zeile.
  String? _next(LoclGroup g) {
    final store = context.store;
    final now = store.now;
    final ms = store.allMeetups.where((m) => m.groupId == g.id && (m.startsAt == null || m.startsAt!.isAfter(now))).toList()
      ..sort((a, b) => (a.startsAt ?? DateTime(9999)).compareTo(b.startsAt ?? DateTime(9999)));
    if (ms.isEmpty) return null;
    final m = ms.first;
    return 'Als Nächstes: ${m.activity ?? 'Aktivität'} · ${meetupWhen(m, now)}';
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
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GroupCard(
                  group: g,
                  subtitle:
                      _next(g) ?? (g.ownerId == store.userId ? 'Von dir · ${membersText(g.memberCount)}' : 'Du bist dabei · ${membersText(g.memberCount)}'),
                  action: Semantics(
                    button: true,
                    label: 'Aktivität in ${g.name} starten',
                    excludeSemantics: true,
                    child: Pressable(
                      onTap: () => startMeetupAnywhere(context, group: g),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle),
                        child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),
              ),
            if (fits.isNotEmpty) ...[
              label('Passt zu dir'),
              for (final g in fits)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GroupCard(
                    group: g,
                    subtitle: (friendsIn[g.id] ?? 0) > 0
                        ? '${friendsIn[g.id] == 1 ? '1 Freund' : '${friendsIn[g.id]} Freunde'} drin · ${membersText(g.memberCount)}'
                        : 'Ihr mögt beide ${_common(g)} · ${membersText(g.memberCount)}',
                    action: join(g),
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
              for (final g in more) Padding(padding: const EdgeInsets.only(bottom: 10), child: GroupCard(group: g, action: join(g))),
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
