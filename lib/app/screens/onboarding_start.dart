import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../data/push.dart';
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
  /// Gerade wird gefragt bzw. die Umgebung geladen (Belal 13.12.: kurzer Lade-Zustand).
  bool _locBusy = false, _pushBusy = false;

  Future<void> _askLocation() async {
    setState(() => _locBusy = true);
    final ok = await context.store.relocate();
    if (mounted) setState(() {
      _loc = ok;
      _locBusy = false;
    });
  }

  Future<void> _askPush() async {
    setState(() => _pushBusy = true);
    final ok = await PushService.requestNow();
    // Kurz stehen lassen, damit man sieht, dass etwas passiert ist.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (mounted) setState(() {
      _push = ok;
      _pushBusy = false;
    });
  }

  Widget _card({required IconData icon, required Color tint, required Color iconColor, required String title, required String why,
          required bool? state, required bool busy, required String busyText, required VoidCallback onTap}) =>
      AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: LoclColors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: state == true ? LoclColors.mint : Colors.transparent, width: 2),
        ),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(16)),
            child: DaleIcon(icon, color: iconColor, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: LoclType.textStrong.copyWith(fontSize: 17)),
              const SizedBox(height: 3),
              Text(
                busy
                    ? busyText
                    : state == false
                        ? 'Geht später in den iOS-Einstellungen.'
                        : why,
                style: LoclType.meta.copyWith(fontSize: 13.5, height: 1.3),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            height: 40,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: busy
                  ? const Center(key: ValueKey('busy'), child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: LoclColors.pink)))
                  : state == true
                      ? const Center(key: ValueKey('ok'), child: Icon(Icons.check_circle_rounded, color: LoclColors.mint, size: 30))
                      : state == false
                          ? Center(key: const ValueKey('no'), child: Icon(Icons.remove_circle_outline_rounded, color: LoclColors.grey, size: 28))
                          : Material(
                              key: const ValueKey('ask'),
                              color: LoclColors.pink,
                              shape: const StadiumBorder(),
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                onTap: onTap,
                                child: Center(child: Text('Erlauben', style: LoclType.textStrong.copyWith(fontSize: 14, color: Colors.white))),
                              ),
                            ),
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final busy = _locBusy || _pushBusy;
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _progress(context, 0.66, '2 von 3', widget.onBack),
            const SizedBox(height: 18),
            Text('Damit dale weiß, was um dich los ist', style: LoclType.title),
            const SizedBox(height: 8),
            Text('Zwei Tipps, dann geht’s los.', style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 22),
            Expanded(
              child: ListView(children: [
                _card(
                  icon: DaleIcons.near,
                  tint: LoclColors.ice,
                  iconColor: const Color(0xFF1F5E96),
                  title: 'Standort',
                  why: 'Was gerade in deiner Nähe los ist. Dein genauer Ort bleibt privat.',
                  state: _loc,
                  busy: _locBusy,
                  busyText: 'Suche, was um dich los ist …',
                  onTap: _askLocation,
                ),
                _card(
                  icon: DaleIcons.bell,
                  tint: LoclColors.blush,
                  iconColor: LoclColors.pink,
                  title: 'Mitteilungen',
                  why: 'Wenn jemand mitmacht, dir schreibt oder Freunde in der Nähe sind.',
                  state: _push,
                  busy: _pushBusy,
                  busyText: 'Einen Moment …',
                  onTap: _askPush,
                ),
              ]),
            ),
            LoclButton(
              label: _loc == null && _push == null ? 'Später' : 'Weiter',
              expand: true,
              variant: _loc == null && _push == null ? LoclButtonVariant.soft : LoclButtonVariant.primary,
              onPressed: busy
                  ? null
                  : () {
                      if (_loc == null) context.store.deferLocation = false;
                      widget.onDone();
                    },
            ),
          ]),
        ),
      ),
    );
  }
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
            _progress(context, 1, '3 von 3', widget.onBack),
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
                      child: Text('Mit Freunden macht\'s mehr Spaß. Hol dir 3 dazu.',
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
