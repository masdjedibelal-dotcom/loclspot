import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../widgets/meetup_card.dart' show startMeetup;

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _load().catchError((_) {}).whenComplete(() {
          if (mounted && _loading) setState(() => _loading = false);
        }));
    _scroll.addListener(() {
      // Ab hier liegt der große Titel unter der Leiste: kompakte Leiste mit Namen zeigen.
      final c = _scroll.offset > 120;
      if (c != _collapsed) setState(() => _collapsed = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Belal 14.12.: beim Nachladen Platzhalter statt kurz leerer Abschnitte.
  bool _loading = true;

  Future<void> _load() async {
    final store = context.store;
    final s = widget.spot;
    final results = await Future.wait<Object?>([
      store.loadFullInfo(s),
      store.ensureCovers([s]),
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
      _loading = false;
      _groups = groups;
      _full = results[0] as PlaceInfo?;
      _moments = results[2] as List<LoclMoment>;
      _events = results[3] as List<LoclEvent>;
      final stats = results[5] as (int, int);
      _live = stats.$1;
      _coming = stats.$2;
      _plans = results[6] as List<(LoclPerson, DateTime)>;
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

  /// K11: Punkt + kurze Zeit statt Satz: grün "bis 22", grau "ab 9" /
  /// "ab Mo 9" / "morgen ab 9" (aus Googles Wochenzeiten).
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
    String short(RegExpMatch m) => m.group(2) == '00' ? '${int.parse(m.group(1)!)}' : '${int.parse(m.group(1)!)}:${m.group(2)}';
    final today = range(now.weekday);
    if (open) {
      if (today == null) return (true, 'Offen');
      if (today.toLowerCase().contains('24')) return (true, 'Rund um die Uhr');
      final all = times.allMatches(today).toList();
      return (true, all.isEmpty ? 'Offen' : 'bis ${short(all.last)}');
    }
    if (today != null) {
      for (final m in times.allMatches(today)) {
        final t = DateTime(now.year, now.month, now.day, int.parse(m.group(1)!), int.parse(m.group(2)!));
        if (t.isAfter(now)) return (false, 'ab ${short(m)}');
      }
    }
    for (var d = 1; d <= 6; d++) {
      final r = range(now.weekday + d);
      final m = r == null ? null : times.firstMatch(r);
      if (m != null) return (false, d == 1 ? 'morgen ab ${short(m)}' : 'ab ${_weekday(now.weekday + d)} ${short(m)}');
    }
    return (false, 'Geschlossen');
  }

  static String _weekday(int d) => const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][(d - 1) % 7];

  Future<void> _checkIn() async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    try {
      await context.store.checkInHere(widget.spot);
      if (!mounted) return;
      setState(() { _checkedIn = true; _live += 1; });
      HapticFeedback.mediumImpact();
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
    final crowd = crowdWord(present, growing: live.growing(s.id));
    final facts = <String>[
      s.categoryLabel,
      if (s.distanceText.isNotEmpty) s.distanceText,
      if ((s.distanceKm ?? 99) < 3) walkText(s.distanceKm),
    ];
    // Wer ist hier: Freunde zuerst, dann wer in den letzten 2 Std. hier gepostet hat.
    final now = store.now;
    final friends = live.friends[s.id] ?? const <LoclPerson>[];
    final people = <LoclPerson>[...friends];
    for (final p in live.people[s.id] ?? const <LoclPerson>[]) {
      if (p.id != store.userId && !people.any((x) => x.id == p.id)) people.add(p);
    }
    for (final m in [..._moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt))) {
      if (now.difference(m.createdAt).inMinutes < 120 && !people.any((p) => p.id == m.author.id)) people.add(m.author);
    }
    final total = present > people.length ? present : people.length;
    final named = friends.isNotEmpty ? friends : people;
    final hereLine = named.isEmpty
        ? (total == 0 ? null : (total == 1 ? '1 Person hier' : '$total hier'))
        : '${named.take(2).map((p) => p.firstName).join(' und ')} ${named.length == 1 ? 'ist' : 'sind'} hier';
    final acts = _spotMeetups(s).where((m) => !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))))).toList()
      ..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    final moments = [..._moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final top = safeTop(context);
    Widget heading(String t, {Widget? trailing, String? note, IconData? icon}) => Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            if (icon != null) ...[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(10)),
                child: DaleIcon(icon, size: 17, color: LoclColors.pink),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(t, style: LoclType.heading.copyWith(fontSize: 18))),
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
                DaleIcon(icon, size: 16, color: const Color(0xFF111111)),
                const SizedBox(width: 6),
                Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111))),
              ]),
            ),
          ),
        );

    // Belal 13.12.: mehr Struktur, ruhiger. Großes Ortsfoto oben, Name darauf,
    // darunter Fakten als Symbol-Chips und "wer ist hier" als eigene Karte.
    final cover = store.coverFor(s) ?? moments.where((m) => m.mediaUrl != null && !m.isVideo).firstOrNull?.mediaUrl;
    final onHead = cover != null ? Colors.white : const Color(0xFF111111);
    Widget chip(IconData icon, String text, {Color? color}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            DaleIcon(icon, size: 15, color: color ?? LoclColors.ink),
            const SizedBox(width: 5),
            Text(text, style: LoclType.meta.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: color ?? LoclColors.ink)),
          ]),
        );
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
       ListView(controller: _scroll, padding: EdgeInsets.zero, children: [
        SizedBox(
          height: top + 250,
          child: Stack(fit: StackFit.expand, children: [
            Container(color: bg),
            if (cover != null) NetImage(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
            else Align(alignment: const Alignment(0.8, 0.1), child: DaleIcon(categoryIcon(s.category), size: 120, color: fg.withValues(alpha: 0.18))),
            if (cover != null)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x55000000), Color(0x00000000), Color(0x00000000), Color(0xB3000000)],
                    stops: [0, 0.3, 0.5, 1],
                  ),
                ),
              ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 16,
              child: Text(_niceName(s.name),
                  maxLines: 3,
                  style: LoclType.title.copyWith(fontSize: _titleSize(s.name) + 4, color: onHead, height: 1.05, letterSpacing: -0.5)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            chip(categoryIcon(s.category), s.categoryLabel, color: fg),
            if (facts.length > 1)
              chip((s.distanceKm ?? 99) < 3 ? DaleIcons.walk : DaleIcons.near,
                  s.distanceText),
            if (status != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: status.$1 ? const Color(0xFF2FA36B) : const Color(0xFFA6A6A6))),
                  const SizedBox(width: 6),
                  Text(status.$2,
                      style: LoclType.meta.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: status.$1 ? const Color(0xFF2F6B4F) : LoclColors.grey)),
                ]),
              ),
            if (crowd != null) chip(DaleIcons.crowd, crowd, color: const Color(0xFFB4501E)),
          ]),
        ),
        // Belal 14.12.: Leute hier wie auf der Aktivitätsseite: Bild + Name.
        if (hereLine != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const LiveDot(size: 9, gradient: true),
                const SizedBox(width: 8),
                Expanded(child: Text(people.isEmpty ? hereLine : 'Gerade hier', style: LoclType.heading.copyWith(fontSize: 18))),
                if (people.isNotEmpty) Text(total == 1 ? '1 Person' : '$total Leute', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
              if (people.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: textScaled(context, 74),
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final p in people.take(20))
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: InkWell(
                          onTap: () => LoclRoutes.person(context, p),
                          child: SizedBox(
                            width: 52,
                            child: Column(children: [
                              personAvatarOf(p, size: 48, ring: store.following.contains(p.id)),
                              const SizedBox(height: 4),
                              Text(p.firstName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w600, color: LoclColors.ink)),
                            ]),
                          ),
                        ),
                      ),
                    if (total > people.length && people.length < 20)
                      Column(children: [
                        Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: Color(0xFF111111), shape: BoxShape.circle),
                          child: Text('+${total - people.length}', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                      ]),
                  ]),
                ),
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
            heading('Live von hier', icon: DaleIcons.live, note: moments.isEmpty ? null : '${moments.length == 1 ? '1 Moment' : '${moments.length} Momente'} · letzte 24 Std.'),
            SizedBox(
              height: 210,
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  if (_loading && moments.isEmpty)
                    for (var i = 0; i < 3; i++)
                      const Padding(padding: EdgeInsets.only(right: 8), child: SkeletonBox(width: 130, height: 210, radius: 18)),
                  for (final (i, m) in moments.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _MomentTile(moment: m, now: now, fallback: bg, onTap: () => LoclRoutes.moments(context, [s.id], start: i)),
                    ),
                  if (!_loading && (moments.isEmpty || _near))
                    Pressable(
                      onTap: () => LoclRoutes.postMoment(context, spot: s),
                      child: Container(
                        width: 130,
                        decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(18)),
                        padding: const EdgeInsets.all(12),
                        // K13: Story-Kachel wie "Deine Story": Kamera mit Plus, ein Wort.
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Stack(clipBehavior: Clip.none, children: [
                            DaleIcon(DaleIcons.camera, color: LoclColors.ink, size: 34),
                            Positioned(
                              right: -6,
                              bottom: -4,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: LoclColors.cream, width: 2)),
                                child: const Icon(Icons.add_rounded, size: 14, color: Colors.white),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 10),
                          Text('Dein Moment', textAlign: TextAlign.center, style: LoclType.textStrong.copyWith(fontSize: 13)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
            // Aktivitäten hier, mit dem einen Plus.
            heading(acts.isEmpty ? 'Aktivitäten hier' : '${acts.length} ${acts.length == 1 ? 'Aktivität' : 'Aktivitäten'} hier',
                icon: DaleIcons.activity, trailing: StartPlusButton(spot: s)),
            if (acts.isEmpty)
              // Ruhig statt pinker Kasten: eine Zeile mit Plus.
              Pressable(
                onTap: () => startMeetup(context, s),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.add_rounded, color: LoclColors.pink),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Starte hier die erste Aktivität', style: LoclType.textStrong.copyWith(fontSize: 14))),
                    Icon(Icons.chevron_right_rounded, color: LoclColors.grey),
                  ]),
                ),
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
              heading('Kommen gleich', icon: DaleIcons.clock),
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
              heading('Events hier', icon: Icons.star_rounded),
              for (final e in _spotEvents(s))
                Padding(padding: const EdgeInsets.only(bottom: 8), child: EventCard(event: e, spot: s, going: store.isGoing(e.id), live: e.isLive(store.now))),
            ],
            if (_groups.isNotEmpty) ...[
              // K14: Gruppen als kleine Chips mit Bild; Tipp öffnet die Gruppe.
              heading('Gruppen, die oft hier sind', icon: DaleIcons.groups),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (g, _) in _groups)
                  Pressable(
                    onTap: () => LoclRoutes.group(context, g),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                      decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        ClipOval(
                          child: Container(
                            width: 28,
                            height: 28,
                            color: g.color,
                            child: g.coverUrl != null
                                ? NetImage(g.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                                : Center(child: Text(g.name.characters.first, style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white))),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(g.name, style: LoclType.textStrong.copyWith(fontSize: 13)),
                      ]),
                    ),
                  ),
              ]),
            ],
            if (info?.address != null || info?.shortAddress != null) ...[
              const SizedBox(height: 18),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _route,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    DaleIcon(DaleIcons.place, size: 18, color: LoclColors.grey),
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
       StatusBarBlur(show: _collapsed, extra: 56),
       Positioned(
         left: 16,
         right: 16,
         top: top + 8,
         child: Row(children: [
           const BackButtonRound(glass: true),
           const Spacer(),
           textButton(DaleIcons.route, 'Route', _route),
           const SizedBox(width: 8),
           textButton(askFriendsIcon, askFriendsLabel, () => inviteFriends(context, s)),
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
