import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import '../widgets/invite.dart' show inviteToDale;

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

/// Schritt 2: sofort etwas zum Mitmachen. 3 passende Aktivitäten dieser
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

  Future<void> _join(LoclGroup g) async {
    HapticFeedback.lightImpact();
    try {
      await context.store.toggleMember(g);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  /// Gruppe als Bildkarte (wie in Community).
  Widget _groupCard(LoclGroup g) {
    final member = context.store.isMember(g.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: textScaled(context, 120),
        child: Stack(fit: StackFit.expand, children: [
          Container(color: g.color),
          if (g.coverUrl != null)
            Image.network(g.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())
          else
            Align(alignment: const Alignment(0.85, -0.6), child: DaleIcon(DaleIcons.groups, size: 64, color: Colors.white.withValues(alpha: 0.5))),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB3000000)]),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 17, color: Colors.white)),
                  const SizedBox(height: 2),
                  Row(children: [
                    const Icon(Icons.person_rounded, size: 14, color: Colors.white70),
                    const SizedBox(width: 4),
                    Text('${g.memberCount}', style: LoclType.meta.copyWith(fontSize: 13, color: Colors.white70)),
                  ]),
                ]),
              ),
              Material(
                color: member ? LoclColors.mint : Colors.white,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: member ? null : () => _join(g),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    child: member
                        ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                        : Text('Beitreten', style: LoclType.textStrong.copyWith(fontSize: 14, color: const Color(0xFF111111))),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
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
            _progress(context, 1, '2 von 2', widget.onBack),
            const SizedBox(height: 18),
            Text('Mach gleich mit', style: LoclType.title),
            const SizedBox(height: 8),
            Text('Das passt zu dir. Ein Tipp reicht, du kannst jederzeit wieder absagen.',
                style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(children: [
                Row(children: [
                  const DaleIcon(DaleIcons.crowd, size: 18, color: LoclColors.pink),
                  const SizedBox(width: 6),
                  Text('Diese Woche', style: LoclType.textStrong.copyWith(fontSize: 16)),
                ]),
                const SizedBox(height: 10),
                if (acts.isEmpty)
                  const EmptyLine('Gerade keine Aktivitäten in deiner Nähe')
                else
                  // Belal 13.12.: Empfehlungen schöner – große Karten mit Bild.
                  for (final m in acts.take(3))
                    Padding(padding: const EdgeInsets.only(bottom: 12), child: MeetupCard(meetup: m, width: null)),
                const SizedBox(height: 4),
                // Go-live-Liste Punkt 3: gleich Freunde holen.
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(22)),
                  child: Row(children: [
                    const DaleIcon(DaleIcons.friends, size: 26, color: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Hol deine Freunde dazu.',
                          style: LoclType.textStrong.copyWith(fontSize: 15, color: Colors.white)),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: LoclColors.pink,
                      shape: const StadiumBorder(),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => inviteToDale(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: Text('Einladen', style: LoclType.textStrong.copyWith(fontSize: 14, color: Colors.white)),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                if (_groups.isNotEmpty) ...[
                  Row(children: [
                    const DaleIcon(DaleIcons.groups, size: 18, color: LoclColors.pink),
                    const SizedBox(width: 6),
                    Text('Gruppen für dich', style: LoclType.textStrong.copyWith(fontSize: 16)),
                  ]),
                  const SizedBox(height: 10),
                  for (final g in _groups) Padding(padding: const EdgeInsets.only(bottom: 12), child: _groupCard(g)),
                ],
              ]),
            ),
            const SizedBox(height: 8),
            LoclButton(label: 'Los geht\'s', expand: true, onPressed: widget.onDone),
          ]),
        ),
      ),
    );
  }
}
