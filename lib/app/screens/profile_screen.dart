import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/locl_store.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../data/badges.dart';
import '../widgets/badges_view.dart';
import '../widgets/login_options.dart';
import '../widgets/spot_map.dart';
import 'onboarding_screen.dart';
import 'settings_screen.dart';
import 'shell_screen.dart';
import '../widgets/legal_links.dart';

/// Eigenes Profil: Gast-Login, Zahlen, besuchte Spots, Einstellungen.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _tab = 'War hier';
  List<LoclSpot> _spots = [];
  Set<String> _loadedFor = {};

  Future<void> _ensureSpots(Set<String> ids) async {
    if (ids.length == _loadedFor.length && ids.containsAll(_loadedFor)) return;
    _loadedFor = ids;
    final store = context.store;
    final spots = await store.fetchSpots(ids.toList());
    await store.ensureInfo(spots);
    if (mounted) setState(() => _spots = spots);
  }

  Future<void> _edit() => editNameAndUsername(context);
  Future<void> _editBio() => editBio(context);

  /// Interessen ändern: daraus entstehen "Gemeinsamkeiten" bei anderen.
  Future<void> _editInterests() async {
    final store = context.store;
    final sel = {...store.interests};
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: LoclColors.white,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Deine Interessen', style: LoclType.heading),
              const SizedBox(height: 4),
              Text('Andere sehen, was ihr gemeinsam habt.', style: LoclType.meta),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (name, _) in loclInterests)
                  LoclChip(label: name, height: 34, selected: sel.contains(name), onTap: () => set(() => sel.contains(name) ? sel.remove(name) : sel.add(name))),
              ]),
              const SizedBox(height: 16),
              LoclButton(label: 'Speichern', expand: true, onPressed: () {
                store.setInterests(sel);
                Navigator.pop(c);
              }),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    if (!store.signedIn) return _guest(context);
    final me = store.me;
    final ids = _tab == 'Gespeichert' ? store.saved : store.visited;
    final myBadges = computeBadges(store.myStats);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureSpots(ids));
    final shown = _spots.where((s) => ids.contains(s.id)).toList();
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, tabBarSpace(context)), children: [
          Row(children: [
            Expanded(child: Text(me?.handle.isNotEmpty == true ? me!.handle : 'Dein Profil', style: LoclType.textStrong.copyWith(fontSize: 16))),
            RoundIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Freunde finden', onPressed: () => LoclRoutes.friends(context)),
            const SizedBox(width: 8),
            RoundIconButton(icon: Icons.settings_outlined, label: 'Einstellungen', onPressed: () => LoclRoutes.settings(context)),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            if (me != null)
              GestureDetector(
                onTap: () => changeAvatar(context),
                child: Stack(children: [
                  personAvatarOf(me, size: 84),
                  Positioned(
                    right: 0, bottom: 0,
                    child: Container(
                      width: 28, height: 28,
                      decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2)),
                      child: const Icon(Icons.add_a_photo_rounded, size: 14, color: Colors.white),
                    ),
                  ),
                ]),
              ),
            const SizedBox(width: 18),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                _stat('${store.visited.length}', 'Spots'),
                _stat('${store.myLists.length}', 'Listen'),
                _stat('${store.following.length}', 'Folge ich'),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Flexible(child: Text(me?.displayName ?? '', style: LoclType.card.copyWith(fontSize: 19), overflow: TextOverflow.ellipsis)),
            if (me != null) ...[const SizedBox(width: 8), LevelBadge(person: me)],
            if (store.streak > 0) Padding(padding: const EdgeInsets.only(left: 6), child: Text('🔥${store.streak}', style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink))),
          ]),
          if (me?.bio != null) ...[
            const SizedBox(height: 4),
            GestureDetector(
              onTap: _editBio,
              child: Text('„${me!.bio!.trim()}“', style: LoclType.text.copyWith(fontSize: 14, color: LoclColors.ink.withValues(alpha: 0.8))),
            ),
          ] else
            TextButton(onPressed: _editBio, style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                child: Text('+ Kurzbeschreibung hinzufügen', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
          if (me?.username == null)
            TextButton(onPressed: _edit, style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text('Nutzernamen wählen, damit Freunde dich finden', style: LoclType.textStrong.copyWith(color: LoclColors.pink))),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: _editInterests,
            child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final i in store.interests)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: LoclColors.line)),
                  child: Text(i, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
                ),
              Text(store.interests.isEmpty ? '+ Interessen wählen' : 'Bearbeiten', style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: LoclButton(label: 'Profil bearbeiten', expand: true, height: 46, variant: LoclButtonVariant.soft, onPressed: () => LoclRoutes.settings(context))),
            const SizedBox(width: 10),
            Expanded(child: LoclButton(label: 'Profil teilen', expand: true, height: 46, variant: LoclButtonVariant.soft,
                onPressed: () => SharePlus.instance.share(ShareParams(
                    text: me?.username != null ? 'Folg mir auf dale: @${me!.username}' : 'Komm zu dale und zeig mir deine Lieblingsorte!')))),
          ]),
          // Inhalte als Tabs, wie auf fremden Profilen.
          const SizedBox(height: 18),
          Row(children: [
            for (final t in const ['War hier', 'Listen', 'Gespeichert', 'Badges'])
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _tab = t),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: _tab == t ? LoclColors.ink : LoclColors.line, width: _tab == t ? 2 : 1)),
                    ),
                    alignment: Alignment.center,
                    child: Text(t, style: LoclType.textStrong.copyWith(fontSize: 14, color: _tab == t ? LoclColors.ink : LoclColors.grey)),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          if (_tab == 'Listen') ...[
            if (store.myLists.isEmpty && store.followedLists.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Center(child: Text('Sammle Spots in Listen oder folge Listen von anderen.', textAlign: TextAlign.center, style: LoclType.text.copyWith(color: LoclColors.grey))),
              )
            else
              GridView.count(
                crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.9,
                children: [for (final l in [...store.myLists, ...store.followedLists]) ListCard(list: l, height: 180)],
              ),
            const SizedBox(height: 8),
            Center(child: TextButton(onPressed: () => LoclRoutes.lists(context), child: Text('Alle Listen öffnen', style: LoclType.textStrong.copyWith(fontSize: 14)))),
          ],
          if (_tab == 'Badges') BadgesSection(badges: myBadges, title: 'Badges'),
          if (_tab == 'War hier') ...[
            _WhereIWas(store: store),
            const SizedBox(height: 16),
            _NeighbourhoodProgress(store: store),
            const SizedBox(height: 16),
          ],
          if (_tab == 'War hier' || _tab == 'Gespeichert') ...[
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(_tab == 'War hier' ? 'Check an Spots ein oder poste einen Moment vor Ort.' : 'Noch nichts gespeichert.',
                      textAlign: TextAlign.center, style: LoclType.text.copyWith(color: LoclColors.grey)),
                ),
              ),
            GridView.count(
              crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4, crossAxisSpacing: 4,
              children: [
                for (final s in shown)
                  GestureDetector(
                    onTap: () => LoclRoutes.spot(context, s),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(fit: StackFit.expand, children: [
                        Container(color: s.mood.color),
                        if (store.coverFor(s) != null) Image.network(store.coverFor(s)!, fit: BoxFit.cover, errorBuilder: (c, e, st) => const SizedBox()),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xAA000000)]),
                          ),
                        ),
                        Positioned(
                          left: 6, right: 6, bottom: 6,
                          child: Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
          ],
        ]),
      ),
    );
  }

  Widget _stat(String v, String l) => Column(children: [Text(v, style: LoclType.card.copyWith(fontSize: 18)), Text(l, style: LoclType.meta.copyWith(fontSize: 12))]);

  Widget _guest(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        body: SafeArea(
          bottom: false,
          child: ListView(padding: EdgeInsets.fromLTRB(20, 30, 20, tabBarSpace(context)), children: [
            Text('Mach mit', style: LoclType.title),
            const SizedBox(height: 10),
            Text('Mit Konto kannst du Momente vor Ort posten, Listen anlegen, Gruppen beitreten und Freunden folgen.',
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


/// Viertel-Fortschritt: wie viele Spots im Umkreis von 1 km schon entdeckt sind,
/// aufgeteilt nach Kategorie.
class _NeighbourhoodProgress extends StatelessWidget {
  const _NeighbourhoodProgress({required this.store});
  final LoclStore store;

  @override
  Widget build(BuildContext context) {
    final around = store.nearby.where((s) => (s.distanceKm ?? 99) <= 1.0).toList();
    if (around.length < 3) return const SizedBox.shrink();
    final done = around.where((s) => store.hasVisited(s.id)).length;
    final byCat = <String, (int, int)>{};
    for (final s in around) {
      final c = s.categoryLabel;
      final (d, t) = byCat[c] ?? (0, 0);
      byCat[c] = (d + (store.hasVisited(s.id) ? 1 : 0), t + 1);
    }
    final cats = byCat.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    final pct = done / around.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Dein Viertel', style: LoclType.heading)),
            Text('$done von ${around.length} entdeckt', style: LoclType.meta),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: pct, minHeight: 10,
              backgroundColor: LoclColors.line, color: LoclColors.pink,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in cats.take(4))
              InfoPill('${c.key} ${c.value.$1}/${c.value.$2}', color: c.value.$1 == c.value.$2 ? LoclColors.mint : null),
          ]),
          const SizedBox(height: 6),
          Text(done == 0
              ? 'Alles im Umkreis von 1 km. Check vor Ort ein, dann füllt sich dein Viertel.'
              : pct >= 1 ? 'Du kennst dein Viertel komplett.' : 'Noch ${around.length - done} Spots in deiner Nähe warten auf dich.',
              style: LoclType.meta.copyWith(color: LoclColors.grey)),
        ]),
      ),
    );
  }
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

  Future<void> _load() async {
    final ids = widget.store.visited;
    if (ids.length == _for.length && ids.containsAll(_for)) return;
    _for = Set.of(ids);
    final spots = await widget.store.fetchSpots(ids.toList());
    if (mounted) setState(() => _spots = spots.where((s) => s.lat != null && s.lng != null).toList());
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    final areas = _spots.map((s) => s.categoryLabel).toSet().length;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(children: [
            Expanded(child: Text('Wo ich war', style: LoclType.heading.copyWith(fontSize: 20))),
            Text('${_spots.length} Orte · $areas Arten', style: LoclType.meta),
          ]),
        ),
        SizedBox(
          height: 210,
          child: _spots.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Deine Karte füllt sich, sobald du an Spots eincheckst oder Momente postest.',
                        textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 14)),
                  ),
                )
              : IgnorePointer(
                  ignoring: false,
                  child: SpotMap(
                    spots: _spots,
                    maxPins: 60,
                    padding: const EdgeInsets.all(20),
                    onSpotTap: (s) => LoclRoutes.spot(context, s),
                  ),
                ),
        ),
      ]),
    );
  }
}
