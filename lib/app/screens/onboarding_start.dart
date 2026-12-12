import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../data/push.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';

Widget _progress(BuildContext context, double value, String label, VoidCallback? onBack) => Row(children: [
      if (onBack != null) RoundIconButton(icon: Icons.arrow_back_ios_new_rounded, label: 'Zurück', onPressed: onBack),
      const SizedBox(width: 12),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: value, minHeight: 8, backgroundColor: LoclColors.lilac, color: LoclColors.pink),
        ),
      ),
      const SizedBox(width: 12),
      Text(label, style: LoclType.meta.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
    ]);

/// Schritt 2: Standort und Mitteilungen, jeweils mit kurzem "Warum".
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key, required this.onDone, this.onBack});
  final VoidCallback onDone;
  final VoidCallback? onBack;

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  bool? _loc, _push;

  Future<void> _askLocation() async {
    final ok = await context.store.relocate();
    if (mounted) setState(() => _loc = ok);
  }

  Future<void> _askPush() async {
    final ok = await PushService.requestNow();
    if (mounted) setState(() => _push = ok);
  }

  Widget _card({required IconData icon, required String title, required String why, required bool? state, required VoidCallback onTap}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: LoclColors.pink, size: 26),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: LoclType.textStrong.copyWith(fontSize: 17))),
            if (state == true) Icon(Icons.check_circle_rounded, color: LoclColors.mint),
          ]),
          const SizedBox(height: 8),
          Text(why, style: LoclType.text.copyWith(color: LoclColors.grey)),
          const SizedBox(height: 12),
          if (state == null)
            LoclButton(label: 'Erlauben', expand: true, onPressed: onTap)
          else
            Text(state ? 'Erlaubt' : 'Nicht erlaubt. Du kannst das später in den iOS-Einstellungen ändern.',
                style: LoclType.meta.copyWith(fontSize: 14)),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _progress(context, 0.66, '2 von 3', widget.onBack),
              const SizedBox(height: 18),
              Text('Damit dale weiß, was um dich los ist', style: LoclType.title),
              const SizedBox(height: 18),
              Expanded(
                child: ListView(children: [
                  _card(
                    icon: Icons.near_me_rounded,
                    title: 'Standort',
                    why: 'Wir zeigen dir, was gerade in deiner Nähe passiert. Andere sehen deinen genauen Standort nie, nur Freunde, wenn du es einschaltest.',
                    state: _loc,
                    onTap: _askLocation,
                  ),
                  _card(
                    icon: Icons.notifications_active_outlined,
                    title: 'Mitteilungen',
                    why: 'Wenn jemand bei deiner Aktivität mitmacht, dir schreibt oder Freunde in der Nähe sind. Ruhezeiten stellst du selbst ein.',
                    state: _push,
                    onTap: _askPush,
                  ),
                ]),
              ),
              LoclButton(
                label: _loc == null && _push == null ? 'Später' : 'Weiter',
                expand: true,
                variant: _loc == null && _push == null ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                onPressed: () {
                  if (_loc == null) context.store.deferLocation = false;
                  widget.onDone();
                },
              ),
            ]),
          ),
        ),
      );
}

/// Schritt 3: sofort etwas zum Mitmachen. 3 passende Aktivitäten dieser
/// Woche und 2 Gruppen, damit niemand in einer leeren App landet.
class StarterScreen extends StatefulWidget {
  const StarterScreen({super.key, required this.onDone, this.onBack});
  final VoidCallback onDone;
  final VoidCallback? onBack;

  @override
  State<StarterScreen> createState() => _StarterScreenState();
}

class _StarterScreenState extends State<StarterScreen> {
  List<LoclGroup> _groups = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      if (store.meetups.isEmpty) await store.loadMeetups();
      if (store.publicGroups.isEmpty) await store.refreshGroups();
    } catch (_) {}
    final mine = store.interests;
    final groups = [...store.publicGroups.where((g) => !store.isMember(g.id))]
      ..sort((a, b) => groupInterests(b).intersection(mine).length.compareTo(groupInterests(a).intersection(mine).length));
    if (mounted) setState(() => _groups = groups.take(2).toList());
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = LiveNow(store);
    final week = store.now.add(const Duration(days: 7));
    final acts = [
      for (final m in store.meetups)
        if (m.host.id != store.userId && (m.startsAt == null || m.startsAt!.isBefore(week))) m,
    ]..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _progress(context, 1, '3 von 3', widget.onBack),
            const SizedBox(height: 18),
            Text('Mach gleich mit', style: LoclType.title),
            const SizedBox(height: 8),
            Text('Das passt zu dir. Ein Tipp reicht, du kannst jederzeit wieder absagen.',
                style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(children: [
                Text('Aktivitäten diese Woche', style: LoclType.textStrong),
                const SizedBox(height: 10),
                if (acts.isEmpty)
                  Text('Gerade noch keine in deiner Nähe. Starte die erste, sobald du drin bist.', style: LoclType.meta.copyWith(fontSize: 14))
                else
                  SizedBox(
                    height: textScaled(context, 188),
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final m in acts.take(3))
                        Padding(padding: const EdgeInsets.only(right: 10), child: Align(alignment: Alignment.topLeft, child: MeetupMini(meetup: m))),
                    ]),
                  ),
                const SizedBox(height: 20),
                Text('Gruppen für dich', style: LoclType.textStrong),
                const SizedBox(height: 6),
                for (final g in _groups)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(backgroundColor: g.color, child: const Icon(Icons.groups_rounded, color: Colors.white)),
                    title: Text(g.name, style: LoclType.textStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(g.about ?? membersText(g.memberCount), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
                    trailing: store.isMember(g.id)
                        ? Icon(Icons.check_circle_rounded, color: LoclColors.mint)
                        : TextButton(
                            onPressed: () async {
                              HapticFeedback.lightImpact();
                              try {
                                await store.toggleMember(g);
                                if (mounted) setState(() {});
                              } catch (e) {
                                if (context.mounted) showLoclSnack(context, errorText(e));
                              }
                            },
                            child: const Text('Beitreten'),
                          ),
                  ),
              ]),
            ),
            LoclButton(label: 'Los geht\'s', expand: true, onPressed: widget.onDone),
          ]),
        ),
      ),
    );
  }
}
