import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';

/// Eine Gruppe: Infos, Beitreten, Events der Gruppe.
class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key, required this.group});
  final LoclGroup group;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  late LoclGroup _group = widget.group;
  List<LoclEvent> _events = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      final g = await store.api.group(_group.id);
      final ev = await store.api.eventsForGroup(_group.id);
      await store.fetchSpots(ev.map((e) => e.spotId).toList());
      await store.ensureInfo([for (final e in ev) if (store.spot(e.spotId) != null) store.spot(e.spotId)!]);
      if (!mounted) return;
      setState(() {
        if (g != null) _group = g;
        _events = ev;
      });
    } catch (_) {
      // Offline: zeigen, was wir haben.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um beizutreten.')) return;
    if (!mounted) return;
    await context.store.toggleMember(_group);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final member = store.isMember(_group.id);
    final c = _group.color;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          Container(
            color: c,
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 70, 20, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_group.name, style: LoclType.title.copyWith(color: LoclColors.onColor(c))),
              const SizedBox(height: 6),
              Text('${_group.memberCount} Mitglieder', style: LoclType.textStrong.copyWith(color: LoclColors.onColor(c))),
              if (_group.about != null && _group.about!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(_group.about!, style: LoclType.text.copyWith(color: LoclColors.onColor(c))),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 120),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: LoclButton(
                    label: member ? 'Du bist Mitglied' : 'Beitreten',
                    icon: member ? Icons.check_rounded : Icons.add_rounded,
                    variant: member ? LoclButtonVariant.success : LoclButtonVariant.primary,
                    expand: true,
                    onPressed: _toggle,
                  ),
                ),
                const SizedBox(width: 10),
                RoundIconButton(
                  icon: Icons.ios_share_rounded, label: 'Teilen',
                  onPressed: () => SharePlus.instance.share(ShareParams(text: 'Komm in die Gruppe „${_group.name}“ auf dale.')),
                ),
              ]),
              if (member) ...[
                const SizedBox(height: 12),
                LoclButton(
                  label: 'Zum Gruppen-Chat', icon: Icons.forum_outlined, expand: true,
                  variant: LoclButtonVariant.soft,
                  onPressed: () => LoclRoutes.groupChat(context, _group),
                ),
              ],
              const SizedBox(height: 22),
              Row(children: [
                const Expanded(child: LoclSectionLabel('Treffen der Gruppe')),
                if (member)
                  TextButton.icon(
                    onPressed: () {
                      showLoclSnack(context, 'Such einen Spot aus und tipp auf „Event planen“.');
                      LoclRoutes.search(context);
                    },
                    icon: const Icon(Icons.add_rounded, color: LoclColors.pink),
                    label: Text('Treffen planen', style: LoclType.textStrong.copyWith(color: LoclColors.pink)),
                  ),
              ]),
              const SizedBox(height: 8),
              if (_loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: LoclColors.pink))),
              if (!_loading && _events.isEmpty)
                Text('Noch kein Treffen geplant.', style: LoclType.meta),
              for (final e in _events)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: EventCard(event: e, spot: store.spot(e.spotId), going: store.isGoing(e.id), live: e.isLive(store.now)),
                ),
            ]),
          ),
        ]),
        const SafeArea(child: Padding(padding: EdgeInsets.fromLTRB(14, 8, 14, 0), child: BackButtonRound(glass: true))),
      ]),
    );
  }
}
