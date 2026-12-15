import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/live_now.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import '../widgets/invite.dart' show inviteToDale;
import '../widgets/detail_parts.dart' show LoadReveal, DetailGrow;
import 'lists_screen.dart' show EventTile, EventRowSkeleton, askFriendsForEvent, eventRowHeight;
import 'login_screen.dart' show LoginScreen;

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

  /// Belal 15.12.: Events kamen ohne Ladezustand nachgesprungen. Bis
  /// Aktivitäten, Events und deren Ortsfotos da sind, steht unter
  /// "Diese Woche" eine Platzhalter-Reihe in Größe der Event-Kacheln.
  bool _loading = true;

  static List<LoclEvent> _weekEvents(LoclStore store) {
    final live = LiveNow.of(store);
    return store.events.where((e) => eventInRange(e, 'Diese Woche', store.now)).toList()
      ..sort((a, b) => live.rankEvent(b).compareTo(live.rankEvent(a)));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      await Future.wait([
        if (store.meetups.isEmpty) store.loadMeetups(),
        if (store.publicGroups.isEmpty) store.refreshGroups(),
        // Events lädt der Start sowieso; hier nur darauf warten (höchstens 6 s).
        if (!store.eventsLoaded) store.eventsReady.timeout(const Duration(seconds: 6), onTimeout: () {}),
      ]);
    } catch (_) {}
    // Ortsfotos der ersten sichtbaren Events gleich mitholen, damit die
    // Kacheln fertig einblenden (nur die, die man sieht; je Ort einmal).
    final evSpots = [
      for (final e in _weekEvents(store).take(3))
        if (e.imageUrl == null)
          if (store.spot(e.spotId) case final sp?) sp,
    ];
    if (evSpots.isNotEmpty) {
      try {
        await store.ensureCovers(evSpots).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    final mine = store.interests;
    final groups = [...store.publicGroups.where((g) => !store.isMember(g.id))]
      ..sort((a, b) => groupInterests(b).intersection(mine).length.compareTo(groupInterests(a).intersection(mine).length));
    if (mounted) {
      setState(() {
        _groups = groups.take(2).toList();
        _loading = false;
      });
    }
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
                  g.memberCount < 5
                      ? Text(groupSizeText(g.memberCount), style: LoclType.meta.copyWith(fontSize: 13, color: Colors.white70))
                      : Row(children: [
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
    final live = LiveNow.of(store);
    final week = store.now.add(const Duration(days: 7));
    final acts = [
      for (final m in store.meetups)
        if (m.host.id != store.userId && (m.startsAt == null || m.startsAt!.isBefore(week))) m,
    ]..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    final events = _weekEvents(store);
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _progress(context, 1, '2 von 2', widget.onBack),
            const SizedBox(height: 18),
            // Belal 14.12.: Einladen über dem Titel, nicht daneben (überlappte).
            const Align(alignment: Alignment.centerRight, child: _InvitePill()),
            const SizedBox(height: 10),
            Text('Mach gleich mit', style: LoclType.title),
            const SizedBox(height: 8),
            Text('Das passt zu dir. Ein Tipp reicht, den Rest erlebst du draußen. Absagen geht jederzeit.',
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
                LoadReveal(
                  loading: _loading,
                  placeholder: const EventRowSkeleton(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (acts.isEmpty && events.isEmpty)
                      const EmptyLine('Gerade keine Aktivitäten in deiner Nähe')
                    else if (acts.isNotEmpty)
                      // Belal 13.12.: Empfehlungen schöner – große Karten mit Bild.
                      MeetupRow(meetups: acts, padding: EdgeInsets.zero),
                    // Leere App (Belal 14.12.): kaum Aktivitäten, dann Events der
                    // Woche, damit der erste Start nicht leer ist.
                    if (acts.length < 3 && events.isNotEmpty) ...[
                      if (acts.isNotEmpty) const SizedBox(height: 16),
                      SizedBox(
                        height: eventRowHeight(context),
                        child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                          for (final e in events.take(8))
                            Padding(padding: const EdgeInsets.only(right: 10), child: EventTile(event: e, onAsk: () => askFriendsForEvent(e, spot: store.spot(e.spotId)))),
                        ]),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(height: 20),
                DetailGrow(
                  show: _groups.isNotEmpty,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const DaleIcon(DaleIcons.groups, size: 18, color: LoclColors.pink),
                      const SizedBox(width: 6),
                      Text('Gruppen für dich', style: LoclType.textStrong.copyWith(fontSize: 16)),
                    ]),
                    const SizedBox(height: 10),
                    for (final g in _groups) Padding(padding: const EdgeInsets.only(bottom: 12), child: _groupCard(g)),
                  ]),
                ),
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

/// Pinke Pille „Freunde einladen“, die sanft pulsiert, damit man drauf drückt.
class _InvitePill extends StatefulWidget {
  const _InvitePill();
  @override
  State<_InvitePill> createState() => _InvitePillState();
}

class _InvitePillState extends State<_InvitePill> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    if (LoginScreen.animate) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Freunde einladen',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => inviteToDale(context),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              final v = Curves.easeInOut.transform(_c.value);
              return Transform.scale(
                scale: 1 + 0.06 * v,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.25 + 0.25 * v), blurRadius: 10 + 12 * v, spreadRadius: 1 + 3 * v)],
                  ),
                  child: child,
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
              decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const DaleIcon(DaleIcons.invite, size: 20, color: Colors.white),
                const SizedBox(width: 6),
                Text('Freunde einladen', style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white)),
              ]),
            ),
          ),
        ),
      );
}
