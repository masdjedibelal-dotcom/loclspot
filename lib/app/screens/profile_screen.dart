import 'package:flutter/material.dart';
import '../data/cached_http.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/locl_store.dart';
import '../routes.dart';
import 'bell_screen.dart' show MyPlans, PlansList;
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/login_options.dart';
import '../widgets/map_frame.dart';
import '../widgets/spot_map.dart';
import 'settings_screen.dart';
import 'shell_screen.dart';
import '../widgets/legal_links.dart';
import '../widgets/profile_share.dart';
import 'lists_screen.dart';
import 'visited_screen.dart';

/// Eigenes Profil: ruhig, Zahlen zum Antippen, eigene Listen und Aktivitäten,
/// "Wo ich war" als Karte mit Zeitachse dahinter.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<LoclPerson>? _friends;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFriends());
  }

  Future<void> _loadFriends() async {
    final store = context.store;
    if (!store.signedIn) return;
    final f = await store.api.friendPeople().catchError((_) => <LoclPerson>[]);
    if (mounted) setState(() => _friends = f);
  }

  Widget _stat(String v, String l, VoidCallback onTap) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Text(v, style: LoclType.card.copyWith(fontSize: 19)),
              Text(l, style: LoclType.meta.copyWith(fontSize: 13)),
            ]),
          ),
        ),
      );

  Widget _heading(String t, {String? action, VoidCallback? onAction}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 26, 0, 10),
        child: Row(children: [
          Expanded(child: Text(t, style: LoclType.heading.copyWith(fontSize: 19))),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action, style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.ink.withValues(alpha: 0.6)))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    if (!store.signedIn) return _guest(context);
    final me = store.me;
    final stats = store.statsOf(store.userId ?? '');
    // Eigene und zugesagte Aktivitäten (Belal 13.12.).
    final friends = _friends;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
        CachedClient.fresh();
            await _loadFriends();
            await store.refreshMyLists();
          },
          child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, tabBarSpace(context)), children: [
            Row(children: [
              Expanded(child: Text(me?.handle.isNotEmpty == true ? me!.handle : 'Dein Profil', style: LoclType.textStrong.copyWith(fontSize: 16))),
              RoundIconButton(icon: Icons.ios_share_rounded, label: 'Profil teilen', onPressed: () => shareProfile(context)),
              const SizedBox(width: 8),
              RoundIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Leute finden', onPressed: () => LoclRoutes.friends(context)),
              const SizedBox(width: 8),
              RoundIconButton(icon: Icons.settings_outlined, label: 'Einstellungen', onPressed: () => LoclRoutes.settings(context)),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              if (me != null)
                GestureDetector(
                  onTap: () => changeAvatar(context),
                  child: Stack(children: [
                    personAvatarOf(me, size: 84),
                    Positioned(
                      right: 0, bottom: 0,
                      child: Container(
                        width: 26, height: 26,
                        decoration: BoxDecoration(color: LoclColors.ink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2)),
                        child: DaleIcon(DaleIcons.camera, size: 13, color: LoclColors.white),
                      ),
                    ),
                  ]),
                ),
              const SizedBox(width: 14),
              // Belal 16.12.: People haben hier ihren festen Platz (Verbundene
              // und darunter Vorschläge), nicht mehr im Postfach.
              _stat(friends == null ? '–' : '${friends.length}', 'Connections', () async {
                await LoclRoutes.friends(context);
                if (mounted) _loadFriends();
              }),
              // Belal 14.12.: Freunde · Momente · Aktivitäten. Besuchte Spots
              // zählen nur ins Level, "Wo ich war" bleibt weiter unten.
              _stat('${stats.moments}', stats.moments == 1 ? 'Moment' : 'Momente',
                  () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VisitedScreen()))),
              _stat('${stats.activities}', stats.activities == 1 ? 'Aktivität' : 'Aktivitäten', () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => Scaffold(
                        backgroundColor: LoclColors.white,
                        appBar: loclAppBar('Meine Aktivitäten'),
                        body: ListView(padding: const EdgeInsets.all(16), children: const [MyPlans()]),
                      )))),
            ]),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => editProfile(context),
              behavior: HitTestBehavior.opaque,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(me?.name ?? '', style: LoclType.card.copyWith(fontSize: 20), overflow: TextOverflow.ellipsis)),
                  if (me != null) LevelBadge(person: me),
                  const SizedBox(width: 6),
                  Icon(Icons.edit_outlined, size: 17, color: LoclColors.grey),
                ]),
                const SizedBox(height: 4),
                // K22: kein Platzhalter-Satz, der Stift neben dem Namen reicht.
                if (me?.bio != null && me!.bio!.trim().isNotEmpty)
                  Text(me.bio!.trim(), style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.ink.withValues(alpha: 0.8))),
                if (store.interests.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final i in store.interests)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: LoclColors.ink.withValues(alpha: 0.05)),
                        child: Text(i, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
                      ),
                  ]),
                ],
              ]),
            ),
            // Eigene und zugesagte Aktivitäten (Belal 13.12.: gehören ins Profil, nicht in die Glocke).
            // "Demnächst": oben zählen nur erlebte Aktivitäten, sonst wirkte
            // "0 Aktivitäten" über einer Liste mit Aktivität falsch (Simulator-Test 14.12.).
            // Belal 17.12.: Profil einheitlich, wie bei den Listen ein Abschnitt
            // mit zwei Chips: selbst gestartet / dabei.
            _heading('Aktivitäten'),
            const _ProfilePlans(),
            _heading('War hier', action: store.visited.isEmpty ? null : 'Alle ansehen',
                onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VisitedScreen()))),
            _WhereIWas(store: store),
            // Belal 17.12.: "Meine Picks" (vorher Listen) mit Eigene / Gespeichert, wie im Tab Picks.
            _heading('Meine Picks'),
            const _ProfileLists(),
          ]),
        ),
      ),
    );
  }

  Widget _guest(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        body: SafeArea(
          bottom: false,
          child: ListView(padding: EdgeInsets.fromLTRB(20, 30, 20, tabBarSpace(context)), children: [
            Text('Mach mit', style: LoclType.title),
            const SizedBox(height: 10),
            Text('Mit Konto machst du bei Aktivitäten mit, trittst Gruppen bei und connectest dich mit Leuten.',
                style: LoclType.text),
            const SizedBox(height: 20),
            LoginOptions(onDone: () {}),
            const SizedBox(height: 20),
            Wrap(alignment: WrapAlignment.center, children: [
              for (final p in LegalPage.values) TextButton(onPressed: p.open, child: Text(p.title)),
            ]),
          ]),
        ),
      );
}


/// „Wo ich war“: alle besuchten Orte auf einer eigenen Karte statt Follower-Zahlen.
class _WhereIWas extends StatefulWidget {
  const _WhereIWas({required this.store});
  final LoclStore store;
  @override
  State<_WhereIWas> createState() => _WhereIWasState();
}

class _WhereIWasState extends State<_WhereIWas> {
  List<LoclSpot> _spots = [];
  Set<String> _for = {};
  bool _loaded = false;

  Future<void> _load() async {
    final ids = widget.store.visited;
    if (ids.length == _for.length && ids.containsAll(_for)) return;
    _for = Set.of(ids);
    final spots = await widget.store.fetchSpots(ids.toList());
    if (mounted) {
      setState(() {
        _loaded = true;
        _spots = spots.where((s) => s.lat != null && s.lng != null).toList();
      });
    }
    // Fotos für die Pins (sonst zeigt die Karte nur Punkte).
    await widget.store.ensureInfo(spots);
    await widget.store.ensureCovers(spots.take(12).toList());
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    // Leer: eine Zeile statt großer grauer Fläche (Belal-Regel Leer-Zustände, Simulator-Test 14.12.).
    if (widget.store.visited.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: EmptyLine('Noch keine Spots besucht', icon: DaleIcons.map),
      );
    }
    // Karte oben in der Kachel: obere Ecken gegen Weichzeichner absichern
    // (siehe RoundedMapFrame).
    return RoundedMapFrame(
      radius: 26,
      background: LoclColors.white,
      bottom: false,
      child: _card(),
    );
  }

  Widget _card() {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 210,
          // Build 72: beim Laden ruhige Fläche statt kurz "Noch keine Spots besucht".
          child: !_loaded && _spots.isEmpty
              ? const SkeletonBox(height: 210, radius: 0)
              : _spots.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Noch keine Spots besucht.',
                        textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 14)),
                  ),
                )
              : IgnorePointer(
                  ignoring: false,
                  child: SpotMap(
                    spots: _spots,
                    maxPins: 60,
                    showAll: true,
                    // Kein Puls-Timer auf der Profil-Karte (spart Neuzeichnen).
                    animate: false,
                    padding: const EdgeInsets.all(20),
                    onSpotTap: (s) => LoclRoutes.spot(context, s),
                  ),
                ),
        ),
      ]),
    );
  }
}


/// Profil-Aktivitäten: "Gestartet" (selbst gestartet) und "Dabei"
/// (zugesagt, auch Events). Nur kommende, wie bisher bei "Demnächst".
class _ProfilePlans extends StatefulWidget {
  const _ProfilePlans();
  @override
  State<_ProfilePlans> createState() => _ProfilePlansState();
}

class _ProfilePlansState extends State<_ProfilePlans> {
  bool _started = true;

  @override
  Widget build(BuildContext context) {
    final plans = PlansList.plansOf(context);
    final started = plans.where((x) => MyPlans.isStarted(context, x)).length;
    final joined = plans.length - started;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Row(children: [
          LoclChip(label: started == 0 ? 'Gestartet' : 'Gestartet · $started', height: 36, selected: _started, onTap: () => setState(() => _started = true)),
          const SizedBox(width: 8),
          LoclChip(label: joined == 0 ? 'Dabei' : 'Dabei · $joined', height: 36, selected: !_started, onTap: () => setState(() => _started = false)),
        ]),
      ),
      MyPlans(started: _started),
    ]);
  }
}

/// Profil-Listen: "Eigene" (selbst erstellt, mit "Neue Liste") und
/// "Gespeichert" (Listen anderer, mit Autor auf der Karte).
class _ProfileLists extends StatefulWidget {
  const _ProfileLists();
  @override
  State<_ProfileLists> createState() => _ProfileListsState();
}

class _ProfileListsState extends State<_ProfileLists> {
  bool _saved = false;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mineIds = store.myLists.map((l) => l.id).toSet();
    final saved = store.followedLists.where((l) => !mineIds.contains(l.id)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Row(children: [
          LoclChip(label: 'Eigene', height: 36, selected: !_saved, onTap: () => setState(() => _saved = false)),
          const SizedBox(width: 8),
          LoclChip(label: saved.isEmpty ? 'Gespeichert' : 'Gespeichert · ${saved.length}', height: 36, selected: _saved, onTap: () => setState(() => _saved = true)),
        ]),
      ),
      if (_saved && saved.isEmpty)
        EmptyLine('Noch keine gespeicherten Picks', icon: Icons.bookmark_border_rounded)
      else
        SizedBox(
          height: 168,
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            if (!_saved) _NewTile(onTap: () => createNewList(context)),
            for (final (i, l) in (_saved ? saved : store.myLists).indexed)
              Padding(
                  padding: EdgeInsets.only(left: !_saved || i > 0 ? 10 : 0),
                  child: SizedBox(width: 150, child: ListCard(list: l, mine: !_saved, height: 168))),
          ]),
        ),
    ]);
  }
}

class _NewTile extends StatelessWidget {
  const _NewTile({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          width: 120,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: LoclColors.line, width: 1.5)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_rounded, size: 28, color: LoclColors.ink),
            const SizedBox(height: 6),
            Text('Neuer Pick', style: LoclType.textStrong.copyWith(fontSize: 14)),
          ]),
        ),
      );
}
