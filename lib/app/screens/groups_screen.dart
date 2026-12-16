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
  String _filter = 'Alle';

  /// Filter nach Gemeinsamkeiten, über Stichwörter in Name und Beschreibung.
  static const filters = <String, List<String>>{
    'Alle': [],
    'Connections drin': [],
    'Sport': ['lauf', 'run', 'sport', 'yoga', 'fußball', 'fussball', 'rad', 'bike', 'klettern', 'bouldern', 'fitness', 'tennis', 'schwimm', 'volley'],
    'Essen & Trinken': ['kaffee', 'coffee', 'brunch', 'essen', 'food', 'wein', 'bier', 'koch', 'dinner', 'frühstück'],
    'Ausgehen': ['bar', 'party', 'club', 'feier', 'afterwork', 'nacht', 'techno', 'tanz'],
    'Kultur': ['kunst', 'museum', 'kino', 'film', 'musik', 'konzert', 'theater', 'lesen', 'buch', 'foto', 'jazz'],
    'Draußen': ['park', 'see', 'isar', 'wandern', 'natur', 'draußen', 'picknick', 'berg'],
    'Spiele': ['spiel', 'brett', 'game', 'quiz', 'schach'],
  };

  bool _matches(LoclGroup g, Map<String, int> friendsIn) {
    if (_filter == 'Alle') return true;
    if (_filter == 'Connections drin') return (friendsIn[g.id] ?? 0) > 0;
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
    return [groupSizeText(g.memberCount), if (n > 0) n == 1 ? '1 Aktivität offen' : '$n Aktivitäten offen'].join(' · ');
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
    final mineShown = mine.where((g) => _matches(g, friendsIn)).toList();
    final discoverShown = discover.where((g) => _matches(g, friendsIn)).toList();
    final fits = discoverShown.where((g) => _common(g) != null || (friendsIn[g.id] ?? 0) > 0).toList();
    final more = discoverShown.where((g) => !fits.contains(g)).toList();
    final now = store.now;
    final groupIds = store.publicGroups.map((g) => g.id).toSet();
    final groupWeek = [
      for (final m in store.allMeetups)
        if (m.groupId != null && groupIds.contains(m.groupId) && !m.isFull && m.startsAt != null && m.startsAt!.isAfter(now) && m.startsAt!.isBefore(now.add(const Duration(days: 7)))) m
    ]..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
    Widget join(LoclGroup g) => LoclButton(
          label: 'Beitreten',
          height: 32,
          variant: LoclButtonVariant.dark,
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
            // Leere App (Belal 14.12.): ohne eigene Gruppen kein leerer
            // "Deine Gruppen"-Block oben, sondern gleich, was diese Woche in
            // den Gruppen läuft, und die Gruppen zum Mitmachen.
            if (mine.isEmpty && groupWeek.isNotEmpty) ...[
              label('Diese Woche in den Gruppen'),
              MeetupRow(meetups: groupWeek, padding: EdgeInsets.zero),
            ],
            if (mine.isNotEmpty) label('Deine Gruppen'),
            if (mine.isNotEmpty && mineShown.isEmpty)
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
              label(mine.isEmpty && fits.isEmpty ? 'Gruppen zum Mitmachen' : 'In deiner Nähe'),
              if (more.isEmpty)
                EmptyCard(title: discover.isEmpty ? 'Noch keine Gruppen in deiner Nähe' : 'Keine Gruppen zu „$_filter“'),
              for (final g in more)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _NearGroupRow(group: g, theme: _theme(g), meta: _meta(g), join: join(g)),
                ),
            ],
            // Belal 14.12.: "Gruppe vorschlagen" klar als Abbinder ganz unten.
            Padding(
              padding: const EdgeInsets.only(top: 28),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
                decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(22)),
                child: Column(children: [
                  DaleIcon(DaleIcons.groups, size: 30, color: LoclColors.ink),
                  const SizedBox(height: 8),
                  Text('Fehlt dir eine Gruppe?', textAlign: TextAlign.center, style: LoclType.heading.copyWith(fontSize: 18)),
                  const SizedBox(height: 4),
                  Text('Sag uns, was du gern mit anderen machen würdest. Wir legen die Gruppe an.',
                      textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 14)),
                  const SizedBox(height: 4),
                  AllLink(label: 'Gruppe vorschlagen', onPressed: () => create(context)),
                ]),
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

/// "Deine Gruppen" (Belal 13.12.: einladender, weniger überladen): großes
/// Bild der Gruppe mit Name, Mitglieder und Live-Punkt als Symbole, Chat oben
/// rechts, die nächste Aktivität als kleine weiße Pille. Kein Plus/Bin dabei
/// mehr auf der Karte (das steht auf der Gruppenseite).
class _MyGroupCard extends StatelessWidget {
  const _MyGroupCard({required this.group, required this.theme});
  final LoclGroup group;
  final String theme;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final (bg, fg) = placeColors(theme);
    final open = _open(context, group);
    final next = open.firstOrNull;
    const white = Colors.white;
    final meta = LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: white);
    return Pressable(
      onTap: () => LoclRoutes.group(context, group),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: textScaled(context, 150),
          child: Stack(fit: StackFit.expand, children: [
            Container(color: bg, alignment: const Alignment(0.8, -0.2), child: Icon(theme == 'other' ? DaleIcons.groups : categoryIcon(theme), color: fg.withValues(alpha: 0.35), size: 90)),
            if (group.coverUrl != null) NetImage(group.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x22000000), Color(0xB0000000)], stops: [0, 0.4, 1]),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 12,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.heading.copyWith(fontSize: 20, color: white)),
                const SizedBox(height: 4),
                Row(children: [
                  const DaleIcon(DaleIcons.friends, size: 14, color: white),
                  const SizedBox(width: 4),
                  Text('${group.memberCount}', style: meta),
                  if (open.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    const LiveDot(color: Color(0xFFFF5C8A)),
                    const SizedBox(width: 4),
                    Text('${open.length} offen', style: meta),
                  ],
                  if (group.ownerId == store.userId) ...[
                    const SizedBox(width: 10),
                    const Icon(Icons.star_rounded, size: 14, color: white),
                  ],
                  const Spacer(),
                  if (next != null)
                    Flexible(
                      flex: 3,
                      child: Pressable(
                        onTap: () => showMeetup(context, next),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: white, borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(activityIcon(next.activity ?? ''), size: 14, color: const Color(0xFF111111)),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(meetupWhen(next, store.now),
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 12, color: const Color(0xFF111111))),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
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
        color: LoclColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: LoclColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => LoclRoutes.group(context, group),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: 96,
              color: bg,
              child: Stack(fit: StackFit.expand, children: [
                Icon(theme == 'other' ? DaleIcons.groups : categoryIcon(theme), color: fg, size: 38),
                if (group.coverUrl != null) NetImage(group.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14)),
                const SizedBox(height: 2),
                Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.grey)),
                const SizedBox(height: 2),
                Text(why, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: placeTextColor(theme))),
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
