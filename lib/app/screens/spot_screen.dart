import 'dart:async';
import 'package:flutter/material.dart';
import 'meetups_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/here.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/spot_map.dart' show categoryIcon;
import '../widgets/invite.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/home_parts.dart';

/// Spot-Seite: Google-Details live, Momente der letzten 24 Stunden,
/// Events hier und wer von deinen Leuten schon da war.
class SpotScreen extends StatefulWidget {
  const SpotScreen({super.key, required this.spot});
  final LoclSpot spot;

  @override
  State<SpotScreen> createState() => _SpotScreenState();
}

class _SpotScreenState extends State<SpotScreen> {
  PlaceInfo? _full;
  List<LoclMoment> _moments = [];
  List<LoclEvent> _events = [];
  int _live = 0;
  int _coming = 0;
  List<(LoclPerson, DateTime)> _plans = [];
  bool _checkedIn = false;
  bool _dismissedHere = false;
  final _scroll = ScrollController();
  bool _collapsed = false;
  List<(LoclGroup, int)> _groups = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _scroll.addListener(() {
      // Ab hier liegt der große Titel unter der Leiste: kompakte Leiste mit Namen zeigen.
      final limit = MediaQuery.sizeOf(context).height * 0.6 - MediaQuery.paddingOf(context).top - 150;
      final c = _scroll.offset > limit;
      if (c != _collapsed) setState(() => _collapsed = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = context.store;
    final s = widget.spot;
    final results = await Future.wait<Object?>([
      store.loadFullInfo(s),
      store.momentsForSpot(s.id).catchError((_) => <LoclMoment>[]),
      store.api.eventsForSpot(s.id).catchError((_) => <LoclEvent>[]),
      store.api.visitsForSpot(s.id, store.following).catchError((_) => <SpotVisit>[]),
      store.api.spotStats(s.id).catchError((_) => (0, 0)),
      store.signedIn ? store.api.plansForSpot(s.id).catchError((_) => <(LoclPerson, DateTime)>[]) : Future.value(<(LoclPerson, DateTime)>[]),
    ]);
    final gs = await store.api.spotGroups(s.id).catchError((_) => <(String, int)>[]);
    final groups = <(LoclGroup, int)>[];
    for (final r in gs) {
      final g = await store.api.group(r.$1).catchError((_) => null);
      if (g != null) groups.add((g, r.$2));
    }
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _full = results[0] as PlaceInfo?;
      _moments = results[1] as List<LoclMoment>;
      _events = results[2] as List<LoclEvent>;
      final stats = results[4] as (int, int);
      _live = stats.$1;
      _coming = stats.$2;
      _plans = results[5] as List<(LoclPerson, DateTime)>;
    });
  }

  Future<void> _route() async {
    final s = widget.spot;
    final uri = _full?.mapsUri != null
        ? Uri.parse(_full!.mapsUri!)
        : Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(s.name)}&query_place_id=${s.placeId}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Nur wer wirklich in der Nähe ist (200 m), kann einchecken.
  bool get _near => (widget.spot.distanceKm ?? 99) <= 0.2;

  /// "Wer ist gerade hier": wer in den letzten 2 Stunden hier gepostet hat
  /// (öffentlich, weil vor Ort gepostet) und Freunde, die eingecheckt sind.
  /// Andere Check-ins nur als Zahl (Datenschutz).
  /// Google liefert manche Namen in GROSSBUCHSTABEN: dann normal schreiben.
  static String _niceName(String n) {
    final letters = n.replaceAll(RegExp(r'[^A-Za-zÄÖÜäöüß]'), '');
    if (letters.length < 4 || letters != letters.toUpperCase()) return n;
    return n.toLowerCase().split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
  }

  /// Lange Einzelwörter (z. B. "Glockenbachwerkstatt") kleiner, damit nichts mitten im Wort umbricht.
  static double _titleSize(String n) {
    final longest = n.split(RegExp(r'\s+')).fold<int>(0, (m, w) => w.length > m ? w.length : m);
    return longest > 18 ? 20 : longest > 14 ? 23 : 26;
  }

  List<LoclEvent> _spotEvents(LoclSpot s) {
    final out = <LoclEvent>[];
    for (final e in [...context.store.events.where((e) => e.spotId == s.id), ..._events]) {
      if (!out.any((x) => x.id == e.id)) out.add(e);
    }
    return out.take(3).toList();
  }

  /// Aktivitäten an diesem Ort, egal ob die Seite aus Feed oder Karte kommt
  /// (nicht nur die im 3-km-Umkreis geladenen).
  List<LoclMeetup> _spotMeetups(LoclSpot s) {
    final store = context.store;
    final seen = <String>{};
    return [
      for (final m in [...store.meetups, ...store.allMeetups])
        if (m.spotId == s.id && seen.add(m.id)) m,
    ];
  }

  /// "Jetzt offen · bis 23:00" bzw. "Geschlossen · öffnet 11:00" aus Googles Wochenzeiten.
  (bool, String)? _openStatus(PlaceInfo? info, List<String> hours) {
    final open = info?.openNow;
    if (open == null) return null;
    final now = context.store.now;
    String? range(int weekday) {
      if (hours.length != 7) return null;
      final l = hours[(weekday - 1) % 7];
      final i = l.indexOf(':');
      return i < 0 ? null : l.substring(i + 1).trim();
    }
    final times = RegExp(r'(\d{1,2}):(\d{2})');
    final today = range(now.weekday);
    if (open) {
      if (today == null) return (true, 'Jetzt offen');
      if (today.toLowerCase().contains('24')) return (true, 'Jetzt offen · rund um die Uhr');
      final all = times.allMatches(today).toList();
      return (true, all.isEmpty ? 'Jetzt offen' : 'Jetzt offen · bis ${all.last.group(0)}');
    }
    if (today != null) {
      for (final m in times.allMatches(today)) {
        final t = DateTime(now.year, now.month, now.day, int.parse(m.group(1)!), int.parse(m.group(2)!));
        if (t.isAfter(now)) return (false, 'Geschlossen · öffnet ${m.group(0)}');
      }
    }
    for (var d = 1; d <= 6; d++) {
      final r = range(now.weekday + d);
      final m = r == null ? null : times.firstMatch(r);
      if (m != null) return (false, 'Geschlossen · öffnet ${d == 1 ? 'morgen' : _weekday(now.weekday + d)} ${m.group(0)}');
    }
    return (false, 'Geschlossen');
  }

  static String _weekday(int d) => const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][(d - 1) % 7];

  Future<void> _checkIn() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um einzuchecken.')) return;
    if (!mounted) return;
    try {
      await context.store.checkInHere(widget.spot);
      if (!mounted) return;
      setState(() { _checkedIn = true; _live += 1; });
      showLoclSnack(context, 'Eingecheckt. Deine Freunde sehen, dass du hier bist.');
      unawaited(HereService.offerAfterCheckIn(context, context.store));
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = widget.spot;
    final info = _full ?? s.info;
    final hours = info?.hours ?? const <String>[];
    final status = _openStatus(info, hours);
    final live = LiveNow(store);
    final (bg, fg) = placeColors(s.category);
    final present = live.count(s.id) > _live ? live.count(s.id) : _live;
    final crowd = crowdWord(present);
    final facts = <String>[
      s.categoryLabel,
      if (s.distanceText.isNotEmpty) s.distanceText,
      if ((s.distanceKm ?? 99) < 3) walkText(s.distanceKm),
    ];
    // Wer ist hier: Freunde zuerst, dann wer in den letzten 2 Std. hier gepostet hat.
    final now = store.now;
    final friends = live.friends[s.id] ?? const <LoclPerson>[];
    final people = <LoclPerson>[...friends];
    for (final m in [..._moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt))) {
      if (now.difference(m.createdAt).inMinutes < 120 && !people.any((p) => p.id == m.author.id)) people.add(m.author);
    }
    final total = present > people.length ? present : people.length;
    final named = friends.isNotEmpty ? friends : people;
    final hereLine = named.isEmpty
        ? (total == 0 ? null : (total == 1 ? '1 Person ist gerade hier' : '$total Leute sind gerade hier'))
        : '${named.take(2).map((p) => p.firstName).join(' und ')} ${named.length == 1 ? 'ist' : 'sind'} hier';
    final extra = total - (named.isEmpty ? total : named.take(2).length);
    final acts = _spotMeetups(s).where((m) => !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))))).toList()
      ..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    final moments = [..._moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final top = MediaQuery.paddingOf(context).top;
    Widget heading(String t, {Widget? trailing, String? note}) => Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(child: Text(t, style: LoclType.heading.copyWith(fontSize: 17))),
            if (note != null) Text(note, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
            if (trailing != null) trailing,
          ]),
        );
    Widget textButton(IconData icon, String label, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Pressable(
            onTap: onTap,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: const Color(0xFF111111)),
                const SizedBox(width: 6),
                Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111))),
              ]),
            ),
          ),
        );

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: ListView(controller: _scroll, padding: EdgeInsets.zero, children: [
        // Kopf in der Farbe der Art (wie Pin und Karte): Zurück, Route,
        // Einladen; Art · Weg · Andrang; großer Name; wer gerade hier ist.
        Container(
          color: bg,
          padding: EdgeInsets.fromLTRB(16, top + 10, 16, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const BackButtonRound(glass: true),
              const Spacer(),
              textButton(Icons.directions_rounded, 'Route', _route),
              const SizedBox(width: 8),
              textButton(Icons.send_rounded, 'Einladen', () => inviteFriends(context, s)),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              // Symbole statt Text (Belal 13.12.): Art, Weg zu Fuß bzw. Entfernung.
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(categoryIcon(s.category), size: 14, color: fg),
                const SizedBox(width: 4),
                Text(s.categoryLabel, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
                if (facts.length > 1) ...[
                  const SizedBox(width: 10),
                  Icon((s.distanceKm ?? 99) < 3 ? Icons.directions_walk_rounded : Icons.near_me_rounded, size: 14, color: fg),
                  const SizedBox(width: 3),
                  Text((s.distanceKm ?? 99) < 3 ? walkText(s.distanceKm).replaceAll(' zu Fuß', '') : s.distanceText,
                      style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
                ],
              ]),
              if (crowd != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFFF0783C), shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(crowd, style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFB4501E))),
                  ]),
                ),
              if (status != null) _OpenText(status: status),
            ]),
            const SizedBox(height: 2),
            Text(_niceName(s.name),
                maxLines: 3,
                style: LoclType.title.copyWith(fontSize: _titleSize(s.name) + 2, color: const Color(0xFF111111), height: 1.1, letterSpacing: -0.5)),
            if (hereLine != null) ...[
              const SizedBox(height: 12),
              Row(children: [
                if (named.isNotEmpty)
                  SizedBox(
                    height: 32,
                    width: 32.0 + 24 * ((named.take(2).length - 1) + (extra > 0 ? 1 : 0)),
                    child: Stack(children: [
                      for (final (i, p) in named.take(2).indexed)
                        Positioned(left: i * 24.0, child: personAvatarOf(p, size: 32, ring: store.following.contains(p.id))),
                      if (extra > 0)
                        Positioned(
                          left: named.take(2).length * 24.0,
                          child: Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: const Color(0xFF6B6B6B), shape: BoxShape.circle, border: Border.all(color: bg, width: 2)),
                            child: Text('+$extra', style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                          ),
                        ),
                    ]),
                  ),
                if (named.isNotEmpty) const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(hereLine, style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111))),
                    if (named.isNotEmpty && extra > 0)
                      Text('und $extra ${extra == 1 ? 'weitere Person' : 'weitere'}', style: LoclType.meta.copyWith(fontSize: 13, color: const Color(0xFF444444))),
                  ]),
                ),
              ]),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Automatisch: wer gerade hier ist, wird gefragt.
            if (_near && !_checkedIn && !_dismissedHere && store.mayAskHere(s.id) && !store.hasVisitedToday(s.id)) ...[
              const SizedBox(height: 14),
              SoftCard(
                color: LoclColors.cream,
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(children: [
                  Icon(Icons.where_to_vote_rounded, color: LoclColors.ink),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Bist du gerade hier?', style: LoclType.textStrong)),
                  TextButton(
                      onPressed: () {
                        store.declineHere(s.id);
                        setState(() => _dismissedHere = true);
                      },
                      child: Text('Nein', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
                  LoclButton(label: 'Ja', height: 36, variant: LoclButtonVariant.dark, onPressed: _checkIn),
                ]),
              ),
            ],
            // Live von hier: große Moment-Kacheln.
            heading('Live von hier', note: moments.isEmpty ? null : '${moments.length == 1 ? '1 Moment' : '${moments.length} Momente'} · letzte 24 Std.'),
            SizedBox(
              height: 210,
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  for (final (i, m) in moments.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _MomentTile(moment: m, now: now, fallback: bg, onTap: () => LoclRoutes.moments(context, [s.id], start: i)),
                    ),
                  if (moments.isEmpty || _near)
                    Pressable(
                      onTap: () => LoclRoutes.postMoment(context, spot: s),
                      child: Container(
                        width: 130,
                        decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(18)),
                        padding: const EdgeInsets.all(12),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.photo_camera_outlined, color: LoclColors.grey, size: 28),
                          const SizedBox(height: 8),
                          Text(moments.isEmpty ? 'Heute noch kein Moment. Bist du da?' : 'Du bist hier? Zeig es.',
                              textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
            // Aktivitäten hier, mit dem einen Plus.
            heading(acts.isEmpty ? 'Aktivitäten hier' : '${acts.length} ${acts.length == 1 ? 'Aktivität' : 'Aktivitäten'} hier',
                trailing: StartPlusButton(spot: s)),
            if (acts.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: const Color(0xFFFFD6E4), borderRadius: BorderRadius.circular(14)),
                child: Text('Noch keine Aktivität hier. Sei die erste Person.', style: LoclType.textStrong.copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
              )
            else ...[
              for (final m in acts.take(5)) Padding(padding: const EdgeInsets.only(bottom: 8), child: ActivityJoinCard(m: m)),
              if (acts.length > 5)
                TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MeetupsScreen(spot: s))),
                  style: TextButton.styleFrom(foregroundColor: LoclColors.ink, padding: EdgeInsets.zero),
                  child: Text('Alle ${acts.length} Aktivitäten', style: LoclType.textStrong.copyWith(fontSize: 14, decoration: TextDecoration.underline)),
                ),
            ],
            // Wer gleich kommt (Namen nur bei Freunden).
            if (_plans.isNotEmpty || _coming > 0) ...[
              heading('Kommen gleich'),
              if (_coming > _plans.length)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                      _plans.isEmpty
                          ? '${_coming == 1 ? '1 Person kommt' : '$_coming Leute kommen'} gleich vorbei'
                          : '+ ${_coming - _plans.length} weitere kommen gleich vorbei',
                      style: LoclType.meta.copyWith(fontSize: 14)),
                ),
              for (final p in _plans)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    personAvatarOf(p.$1, size: 34),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${p.$1.firstName} kommt um ${_hm(p.$2)}', style: LoclType.textStrong.copyWith(fontWeight: FontWeight.w600, fontSize: 14))),
                  ]),
                ),
            ],
            if (_spotEvents(s).isNotEmpty) ...[
              heading('Events hier'),
              for (final e in _spotEvents(s))
                Padding(padding: const EdgeInsets.only(bottom: 8), child: EventCard(event: e, spot: s, going: store.isGoing(e.id), live: e.isLive(store.now))),
            ],
            if (_groups.isNotEmpty) ...[
              heading('Gruppen, die oft hier sind'),
              for (final (g, n) in _groups)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GroupRow(
                    group: g,
                    subtitle: '${n == 1 ? '1 Mitglied war' : '$n Mitglieder waren'} schon hier',
                    trailing: store.isMember(g.id)
                        ? null
                        : LoclButton(
                            label: 'Beitreten',
                            height: 34,
                            variant: LoclButtonVariant.soft,
                            onPressed: () async {
                              if (!await ensureSignedIn(context, reason: 'Melde dich an, um beizutreten.')) return;
                              if (context.mounted) await context.store.toggleMember(g);
                              if (mounted) setState(() {});
                            },
                          ),
                  ),
                ),
            ],
            if (info?.address != null || info?.shortAddress != null) ...[
              const SizedBox(height: 18),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _route,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(Icons.place_outlined, size: 18, color: LoclColors.grey),
                    const SizedBox(width: 10),
                    Expanded(child: Text(info!.address ?? info.shortAddress!, style: LoclType.meta.copyWith(fontSize: 13))),
                  ]),
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Center(child: GoogleAttribution()),
          ]),
        ),
      ]),
    );
  }
}

/// Moment-Kachel "Live von hier" (130 x 210): Bild, wer und wann, Text.
class _MomentTile extends StatelessWidget {
  const _MomentTile({required this.moment, required this.now, required this.fallback, required this.onTap});
  final LoclMoment moment;
  final DateTime now;
  final Color fallback;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = moment;
    return Pressable(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          width: 130,
          height: 210,
          child: Stack(fit: StackFit.expand, children: [
            Container(color: fallback),
            if (m.mediaUrl != null && !m.isVideo) NetImage(m.mediaUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
            if (m.isVideo) const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 36)),
            Positioned(
              left: 8,
              top: 8,
              child: Row(children: [
                personAvatarOf(m.author, size: 26, ring: true),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(8)),
                  child: Text(m.agoText(now), style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF111111))),
                ),
              ]),
            ),
            if ((m.caption ?? '').isNotEmpty)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(10)),
                  child: Text(m.caption!, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF111111))),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _OpenText extends StatelessWidget {
  const _OpenText({required this.status});
  final (bool, String) status;
  @override
  Widget build(BuildContext context) {
    final (open, text) = status;
    final parts = text.split(' · ');
    final base = LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: parts.first, style: base.copyWith(color: open ? const Color(0xFF2F6B4F) : const Color(0xFFA0365A))),
        if (parts.length > 1) TextSpan(text: ' · ${parts.sublist(1).join(' · ')}', style: base.copyWith(color: const Color(0xFF444444), fontWeight: FontWeight.w600)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
