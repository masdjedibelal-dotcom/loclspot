import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/meetup_card.dart';
import 'meetups_screen.dart';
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
    final r = await showTextPrompt(context, title: 'Neue Gruppe', label: 'Name', hint: 'z. B. Laufen am Isarufer', secondLabel: 'Worum geht es? (optional)', action: 'Gruppe gründen');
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
  String? _tab;
  String _filter = 'Alle';
  String _section = 'Aktivitäten';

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
    final tab = _tab ?? 'Alle';
    final own = mine.where((g) => g.ownerId == store.userId).toList();
    final mineShown = mine.where((g) => _matches(g, friendsIn)).toList();
    final discoverShown = discover.where((g) => _matches(g, friendsIn)).toList();
    final upcoming = store.events.where((e) => e.groupId != null && mineIds.contains(e.groupId)).take(3).toList();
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
            // Eine Zeile wie bei Aktivitäten: links die Auswahl (Alle / Meine /
            // Eigene), Trenner, dann die Themen.
            SizedBox(
              height: 36,
              child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                SelectPill(
                  icon: tab == 'Alle' ? Icons.groups_rounded : tab == 'Meine' ? Icons.how_to_reg_rounded : Icons.star_rounded,
                  label: tab,
                  onTap: (b) async {
                    final t = await showGlassMenu<String>(b, [
                      GlassMenuItem('Alle', Icons.groups_rounded, 'Alle Gruppen', selected: tab == 'Alle'),
                      GlassMenuItem('Meine', Icons.how_to_reg_rounded, 'Meine (beigetreten)', selected: tab == 'Meine'),
                      GlassMenuItem('Eigene', Icons.star_rounded, 'Eigene (von mir gegründet)', selected: tab == 'Eigene'),
                    ]);
                    if (t != null) setState(() => _tab = t);
                  },
                ),
                const FilterDivider(),
                for (final f in filters.keys)
                  if (f != 'Alle')
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: SmallChip(
                        label: f,
                        selected: _filter == f,
                        onTap: () => setState(() => _filter = _filter == f ? 'Alle' : f),
                      ),
                    ),
              ]),
            ),
            const SizedBox(height: 14),
            if (tab == 'Meine' || tab == 'Eigene') ...[
              if ((tab == 'Eigene' ? own : mine).isEmpty)
                EmptyCard(
                  icon: Icons.groups_outlined,
                  title: tab == 'Eigene' ? 'Noch keine eigene Gruppe' : 'Noch in keiner Gruppe',
                  text: tab == 'Eigene' ? 'Gründe eine für dein Thema, wir zeigen sie Leuten in der Nähe.' : 'Tritt einer bei oder gründe deine eigene.',
                  action: 'Gruppe gründen',
                  onAction: () => create(context),
                )
              else if (mineShown.isEmpty)
                Text('Keine deiner Gruppen passt zu „$_filter“.', style: LoclType.meta),
              for (final g in mineShown)
                if (tab == 'Meine' || g.ownerId == store.userId)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GroupCard(group: g, subtitle: g.ownerId == store.userId ? 'Von dir · ${membersText(g.memberCount)}' : null),
                ),
            ] else ...[
              for (final g in mineShown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GroupCard(group: g, subtitle: g.ownerId == store.userId ? 'Von dir · ${membersText(g.memberCount)}' : 'Du bist dabei · ${membersText(g.memberCount)}'),
                ),
              if (discoverShown.isEmpty && mineShown.isEmpty)
                Text(discover.isEmpty ? 'Noch keine weiteren Gruppen. Gründ doch die erste.' : 'Gerade keine Gruppe zu „$_filter“. Gründe doch eine.', style: LoclType.meta),
              for (final g in discoverShown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GroupCard(
                    group: g,
                    subtitle: (friendsIn[g.id] ?? 0) > 0 ? '${friendsIn[g.id] == 1 ? '1 Freund' : '${friendsIn[g.id]} Freunde'} drin · ${membersText(g.memberCount)}' : null,
                    action: LoclButton(
                      label: 'Beitreten',
                      height: 32,
                      variant: LoclButtonVariant.dark,
                      onPressed: () async {
                        if (!await ensureSignedIn(context, reason: 'Melde dich an, um beizutreten.')) return;
                        if (context.mounted) await context.store.toggleMember(g);
                        _loadRec();
                      },
                    ),
                  ),
                ),
            ],
          ]),
        ),
      ]),
    );
    // Oben zwei Bereiche: Gesuche (Leute finden) und Gruppen.
    final body = Column(children: [
      if (!embedded)
        TabHeader(title: 'Community', actions: [
          RoundIconButton(
            icon: Icons.add_rounded,
            label: _section == 'Aktivitäten' ? 'Aktivität starten' : 'Gruppe gründen',
            background: LoclColors.pink,
            foreground: LoclColors.white,
            onPressed: () => _section == 'Aktivitäten' ? startMeetupAnywhere(context) : create(context),
          ),
        ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
          child: Row(children: [
            for (final t in const ['Aktivitäten', 'Gruppen'])
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _section = t),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _section == t ? LoclColors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: _section == t ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)] : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(t, style: LoclType.textStrong.copyWith(fontSize: 14, color: _section == t ? LoclColors.ink : LoclColors.grey)),
                  ),
                ),
              ),
          ]),
        ),
      ),
      Expanded(
        child: _section == 'Aktivitäten'
            ? MeetupsList(padding: EdgeInsets.fromLTRB(14, 0, 14, tabBarSpace(context)))
            : list,
      ),
    ]);
    if (embedded) return body;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(bottom: false, child: body),
    );
  }
}
