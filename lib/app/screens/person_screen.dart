import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/detail_parts.dart';
import '../widgets/report_sheet.dart';

/// Profil einer anderen Person: folgen, Listen, besuchte Spots.
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.person});
  final LoclPerson person;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  late LoclPerson _p = widget.person;
  List<LoclList> _lists = [];
  List<LoclSpot> _visited = [];
  String _tab = 'War hier'; // Belal 14.12.: War hier zuerst, dann Listen
  int _visitedShown = 12;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      final results = await Future.wait([
        store.api.profile(_p.id),
        store.api.listsOf(_p.id),
        store.api.visitedSpotIds(_p.id),
      ]);
      final visitedIds = (results[2] as List<String>).take(120).toList();
      final spots = await store.fetchSpots(visitedIds);
      await store.ensureInfo(spots);
      if (!mounted) return;
      setState(() {
        _p = (results[0] as LoclPerson?) ?? _p;
        _lists = (results[1] as List<LoclList>).where((l) => l.isPublic).toList();
        _visited = spots;
      });
      _loadCovers(0);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Titelbilder für "War hier" (Belal 14.12.: Kacheln blieben grau, weil hier
  /// nie Fotos angefragt wurden). Immer nur der gerade sichtbare 12er-Block,
  /// ein Aufruf pro Block; der Store fragt jeden Ort pro Sitzung nur einmal.
  void _loadCovers(int from) {
    if (from >= _visited.length) return;
    context.store.ensureCovers(_visited.skip(from).take(12).toList());
  }

  Future<void> _follow() async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    await context.store.toggleFollow(_p.id);
    _load();
  }

  void _menu() {
    final store = context.store;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Melden'),
            onTap: () async {
              Navigator.pop(ctx);
              await reportContent(context, type: 'profile', id: _p.id, what: 'Profil');
            },
          ),
          ListTile(
            leading: const Icon(Icons.block_rounded),
            title: const Text('Blockieren'),
            onTap: () async {
              Navigator.pop(ctx);
              if (!await ensureSignedIn(context)) return;
              await store.api.block(_p.id);
              await store.refreshNearby();
              if (mounted) {
                showLoclSnack(context, '${_p.displayName} ist blockiert.');
                Navigator.maybePop(context);
              }
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final me = store.userId == _p.id;
    final following = store.isFollowing(_p.id);
    final stats = store.statsOf(_p.id);
    final mine = store.myInterests;
    final shared = _p.interests.where(mine.contains).toList();
    final rest = _p.interests.where((i) => !mine.contains(i)).toList();

    Future<void> message() async {
      if (!await ensureSignedIn(context)) return;
      if (context.mounted) LoclRoutes.dm(context, _p);
    }

    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar(_p.handle.isNotEmpty ? _p.handle : _p.displayName, actions: [
        if (!me) RoundIconButton(icon: Icons.more_horiz_rounded, label: 'Mehr', onPressed: _menu),
      ]),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          // Infinite Scroll: am Ende weitere Orte zeigen.
          if (_tab == 'War hier' && n.metrics.extentAfter < 400 && _visitedShown < _visited.length) {
            _loadCovers(_visitedShown);
            setState(() => _visitedShown += 12);
          }
          return false;
        },
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
          // 1) Kopf: Avatar links, Zahlen rechts (kompakt wie bei Social Apps).
          Row(children: [
            personAvatarOf(_p, size: 84),
            const SizedBox(width: 18),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                // Belal 14.12.: Freunde · Momente · Aktivitäten.
                _Stat(value: stats.friends, label: stats.friends == 1 ? 'Freund' : 'Freunde'),
                _Stat(value: stats.moments, label: stats.moments == 1 ? 'Moment' : 'Momente'),
                _Stat(value: stats.activities, label: stats.activities == 1 ? 'Aktivität' : 'Aktivitäten'),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Flexible(child: Text(_p.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 19))),
            LevelBadge(person: _p),
          ]),
          if (_p.bio != null && _p.bio!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('„${_p.bio!.trim()}“', style: LoclType.text.copyWith(fontSize: 14, color: LoclColors.ink.withValues(alpha: 0.8))),
            ),
          // 2) Gemeinsamkeiten: nur Gemeinsames ist farbig, der Rest neutral.
          if (_p.interests.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (!me && shared.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(shared.length == 1 ? 'Ihr habt 1 Gemeinsamkeit' : 'Ihr habt ${shared.length} Gemeinsamkeiten',
                    style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.pink, fontWeight: FontWeight.w700)),
              ),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final i in me ? _p.interests : shared) _Interest(i, highlight: !me),
              if (!me) for (final i in rest) _Interest(i),
            ]),
          ],
          // 3) Aktionen: zwei schlanke Knöpfe. Bei Freunden ist "Nachricht" der Hauptknopf.
          if (!me) ...[
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: LoclButton(
                  label: following ? 'Folgst du' : 'Folgen',
                  height: 40,
                  variant: following ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                  expand: true,
                  onPressed: _follow,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LoclButton(
                  label: 'Nachricht',
                  height: 40,
                  variant: following ? LoclButtonVariant.primary : LoclButtonVariant.soft,
                  expand: true,
                  onPressed: message,
                ),
              ),
            ]),
          ],
          // 4) Inhalte als Tabs.
          const SizedBox(height: 18),
          Row(children: [
            for (final t in const ['War hier', 'Listen'])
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
          // Belal 14.12.: beim Nachladen Platzhalter statt "Noch keine …".
          // Build 72: nur eine Reihe (ungefähr so hoch wie der Leer-Hinweis),
          // danach weich überblenden statt springen.
          LoadReveal(
            loading: _loading,
            placeholder: GridView.count(
              crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4, crossAxisSpacing: 4,
              children: [for (var i = 0; i < 3; i++) const SkeletonBox(radius: 6)],
            ),
            child: _tab == 'Listen'
                ? (_lists.isEmpty
                    ? const EmptyCenter('Noch keine öffentlichen Listen')
                    : GridView.count(
                        crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.9,
                        children: [for (final l in _lists.reversed) ListCard(list: l, height: 180)],
                      ))
                : (_visited.isEmpty
                    ? const EmptyCenter('Noch keine Spots besucht')
                    : GridView.count(
                        crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 4, crossAxisSpacing: 4,
                        children: [for (final s in _visited.take(_visitedShown)) _SpotTile(spot: s)],
                      )),
          ),
          // Go-live-Liste Punkt 6: Melden/Blockieren sichtbar, nicht nur im Menü.
          if (!me) ...[
            const SizedBox(height: 28),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              TextButton.icon(
                onPressed: () => reportContent(context, type: 'profile', id: _p.id, what: 'Profil'),
                icon: Icon(Icons.flag_outlined, size: 16, color: LoclColors.grey),
                label: Text('Melden', style: LoclType.meta.copyWith(fontSize: 13)),
              ),
              Text('·', style: LoclType.meta),
              TextButton.icon(
                onPressed: () async {
                  if (await blockPerson(context, id: _p.id, name: _p.displayName) && context.mounted) Navigator.maybePop(context);
                },
                icon: Icon(Icons.block_rounded, size: 16, color: LoclColors.grey),
                label: Text('Blockieren', style: LoclType.meta.copyWith(fontSize: 13)),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _Interest extends StatelessWidget {
  const _Interest(this.text, {this.highlight = false});
  final String text;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: highlight ? LoclColors.blush : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: highlight ? LoclColors.blush : LoclColors.line),
        ),
        child: Text(text, style: LoclType.meta.copyWith(fontSize: 13, color: highlight ? LoclColors.pink : LoclColors.ink, fontWeight: highlight ? FontWeight.w700 : FontWeight.w500)),
      );
}

/// Quadratische Kachel im Raster "War hier": Titelbild + Name.
class _SpotTile extends StatelessWidget {
  const _SpotTile({required this.spot});
  final LoclSpot spot;
  @override
  Widget build(BuildContext context) {
    final img = context.store.coverFor(spot);
    return GestureDetector(
      onTap: () => LoclRoutes.spot(context, spot),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(fit: StackFit.expand, children: [
          SpotFallback(spot),
          if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (c, e, st) => const SizedBox()),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xAA000000)]),
            ),
          ),
          Positioned(
            left: 6, right: 6, bottom: 6,
            child: Text(spot.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
          ),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final int value;
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(children: [
          Text('$value', style: LoclType.card.copyWith(fontSize: 18)),
          Text(label, style: LoclType.meta.copyWith(fontSize: 12)),
        ]),
      );
}
