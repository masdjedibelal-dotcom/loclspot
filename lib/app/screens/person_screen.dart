import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../data/badges.dart';
import '../widgets/badges_view.dart';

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
  int _followers = 0;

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
        store.api.followerCount(_p.id),
      ]);
      final visitedIds = (results[2] as List<String>).take(30).toList();
      final spots = await store.fetchSpots(visitedIds);
      await store.ensureInfo(spots);
      if (!mounted) return;
      setState(() {
        _p = (results[0] as LoclPerson?) ?? _p;
        _lists = (results[1] as List<LoclList>).where((l) => l.isPublic).toList();
        _visited = spots;
        _followers = results[3] as int;
      });
    } catch (_) {}
  }

  Future<void> _follow() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Leuten zu folgen.')) return;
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
              if (!await ensureSignedIn(context)) return;
              await store.api.report('profile', _p.id, 'Unangemessen');
              if (mounted) showLoclSnack(context, 'Danke, wir schauen uns das an.');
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
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          Row(children: [
            const BackButtonRound(),
            const Spacer(),
            if (!me) RoundIconButton(icon: Icons.more_horiz_rounded, label: 'Mehr', onPressed: _menu),
          ]),
          const SizedBox(height: 16),
          Center(child: personAvatarOf(_p, size: 96)),
          const SizedBox(height: 12),
          Center(child: Text(_p.displayName, style: LoclType.title.copyWith(fontSize: 30))),
          if (_p.handle.isNotEmpty) Center(child: Text(_p.handle, style: LoclType.meta)),
          Padding(padding: const EdgeInsets.only(top: 12), child: BadgesSection(badges: computeBadges(pseudoStats(_p)), title: 'Badges')),
          if (_p.bio != null && _p.bio!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_p.bio!, textAlign: TextAlign.center, style: LoclType.text),
          ],
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Stat(value: _visited.length, label: 'Spots'),
            _Stat(value: _lists.length, label: 'Listen'),
            _Stat(value: _followers, label: 'Follower'),
          ]),
          const SizedBox(height: 14),
          if (!me)
            Row(children: [
              Expanded(
                child: LoclButton(
                  label: following ? 'Du folgst' : 'Folgen',
                  icon: following ? Icons.check_rounded : Icons.person_add_alt_1_rounded,
                  variant: following ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                  expand: true,
                  onPressed: _follow,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LoclButton(
                  label: 'Nachricht', icon: Icons.chat_bubble_outline_rounded,
                  variant: LoclButtonVariant.soft, expand: true,
                  onPressed: () async {
                    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Nachrichten zu schreiben.')) return;
                    if (context.mounted) LoclRoutes.dm(context, _p);
                  },
                ),
              ),
            ]),
          const SizedBox(height: 22),
          if (_lists.isNotEmpty) ...[
            const LoclSectionLabel('Listen'),
            const SizedBox(height: 8),
            for (final l in _lists) Padding(padding: const EdgeInsets.only(bottom: 10), child: ListCard(list: l, height: 120)),
            const SizedBox(height: 10),
          ],
          const LoclSectionLabel('War schon hier'),
          const SizedBox(height: 8),
          if (_visited.isEmpty) Text('Noch keine Spots markiert.', style: LoclType.meta),
          if (_visited.isNotEmpty) SpotCarousel(spots: _visited, padding: EdgeInsets.zero),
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
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(children: [
          Text('$value', style: LoclType.heading),
          Text(label, style: LoclType.meta),
        ]),
      );
}
