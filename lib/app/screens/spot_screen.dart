import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'meetups_screen.dart';
import '../widgets/story_share.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/here.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/invite.dart';
import '../widgets/add_to_list_sheet.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/live_window.dart';
import '../widgets/meetup_card.dart';
import '../widgets/common.dart';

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
  List<SpotVisit> _visits = [];
  int _live = 0;
  int _coming = 0;
  List<(LoclPerson, DateTime)> _plans = [];
  bool _checkedIn = false;
  bool _dismissedHere = false;
  bool _hoursOpen = false;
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
      _visits = results[3] as List<SpotVisit>;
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

  bool _hasNow(LoclSpot s) {
    final store = context.store;
    return _moments.isNotEmpty || _spotMeetups(s).isNotEmpty || _plans.isNotEmpty || _coming > 0 ||
        (store.live[s.id] ?? 0) > 0 || (LiveNow(store).friends[s.id]?.isNotEmpty ?? false);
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

  bool _allEmpty(LoclSpot s) {
    final store = context.store;
    return _moments.isEmpty && _spotEvents(s).isEmpty && _spotMeetups(s).isEmpty &&
        _plans.isEmpty && _coming == 0 && _visits.isEmpty && (store.live[s.id] ?? 0) == 0;
  }

  Widget _hereNow(LoclSpot s) {
    final store = context.store;
    final now = store.now;
    final people = <LoclPerson>[];
    for (final m in [..._moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt))) {
      if (now.difference(m.createdAt).inMinutes < 120 && !people.any((p) => p.id == m.author.id)) people.add(m.author);
    }
    for (final p in LiveNow(store).friends[s.id] ?? const <LoclPerson>[]) {
      if (!people.any((x) => x.id == p.id)) people.insert(0, p);
    }
    final others = (store.live[s.id] ?? 0) - people.length;
    if (people.isEmpty && others <= 0) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LoclSectionLabel('Wer ist gerade hier${others > 0 ? ' · +$others' : ''}'),
        const SizedBox(height: 8),
        SizedBox(
          height: 78,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final p in people)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Pressable(
                  onTap: () => LoclRoutes.person(context, p),
                  child: Column(children: [
                    personAvatarOf(p, size: 50, ring: store.following.contains(p.id)),
                    const SizedBox(height: 4),
                    Text(p.firstName, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            if (people.isEmpty)
              Center(child: Text('${others == 1 ? '1 Person ist' : '$others Leute sind'} gerade eingecheckt.', style: LoclType.meta.copyWith(fontSize: 14))),
          ]),
        ),
      ]),
    );
  }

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
    final photo = info?.photos.isNotEmpty == true ? info!.photos.first : null;
    final hours = info?.hours ?? const <String>[];
    final facts = <String>[
      s.categoryLabel,
      if (s.distanceText.isNotEmpty) s.distanceText,
    ];
    final status = _openStatus(info, hours);
    final top = store.isTopSpot(s);

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        ListView(controller: _scroll, padding: EdgeInsets.zero, children: [
          // Vollbild-Titelbild, Name und Fakten liegen direkt auf dem Bild.
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.6,
            child: Stack(fit: StackFit.expand, children: [
              SpotFallback(s),
              if ((photo?.url ?? store.coverFor(s)) != null)
                NetImage(photo?.url ?? store.coverFor(s)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    stops: [0, 0.25, 0.55, 1],
                    colors: [Color(0x55000000), Color(0x00000000), Color(0x00000000), Color(0xDD000000)],
                  ),
                ),
              ),
              Positioned(
                left: 18, right: 18, bottom: 46,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (_live > 0) ...[LivePill(count: _live, onPhoto: true), const SizedBox(height: 10)],
                  Text(_niceName(s.name), maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: LoclType.title.copyWith(fontSize: _titleSize(s.name), color: Colors.white, height: 1.08, letterSpacing: -0.5)),
                  const SizedBox(height: 6),
                  Text(facts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: LoclType.meta.copyWith(fontSize: 14, color: Colors.white.withValues(alpha: 0.9))),
                  if (status != null || top) ...[
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      if (status != null) _GlassPill(child: _OpenText(status: status, onPhoto: true)),
                      if (top)
                        _GlassPill(
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFC94D)),
                            const SizedBox(width: 4),
                            Text('Top bei dale', style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                          ]),
                        ),
                    ]),
                  ],
                ]),
              ),
              if (photo?.by != null)
                Positioned(
                  right: 10, bottom: 40,
                  child: Text('Foto: ${photo!.by}', style: LoclType.meta.copyWith(color: Colors.white.withValues(alpha: 0.7), fontSize: 10)),
                ),
            ]),
          ),
          Transform.translate(
            offset: const Offset(0, -28),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 60),
              decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Die zwei Haupt-Aktionen ganz oben.
                // Automatisch: wer gerade hier ist, wird gefragt (statt "War hier").
                if (_near && !_checkedIn && !_dismissedHere && store.mayAskHere(s.id) && !store.hasVisitedToday(s.id)) ...[
                  SoftCard(
                    color: LoclColors.cream,
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(children: [
                      Icon(Icons.where_to_vote_rounded, color: LoclColors.ink),
                      const SizedBox(width: 10),
                      Expanded(child: Text('Bist du gerade hier?', style: LoclType.textStrong)),
                      TextButton(onPressed: () { store.declineHere(s.id); setState(() => _dismissedHere = true); }, child: Text('Nein', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
                      LoclButton(label: 'Ja', height: 36, variant: LoclButtonVariant.dark, onPressed: _checkIn),
                    ]),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_checkedIn) ...[
                  Row(children: [
                    const Icon(Icons.check_circle_rounded, color: LoclColors.mint, size: 18),
                    const SizedBox(width: 6),
                    Text('Du bist hier eingecheckt', style: LoclType.textStrong.copyWith(fontSize: 14)),
                  ]),
                  const SizedBox(height: 12),
                ],
                // Hauptknopf je nach Entfernung: weiter weg "Hingehen", vor Ort
                // "Moment posten". Darunter Aktivität starten und Einladen.
                LoclButton(
                  label: _near ? 'Moment posten' : (s.distanceKm != null ? 'Hingehen · ${walkText(s.distanceKm)}' : 'Hingehen'),
                  icon: _near ? Icons.photo_camera_rounded : Icons.directions_walk_rounded,
                  expand: true,
                  onPressed: _near ? () => LoclRoutes.postMoment(context, spot: s) : _route,
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: LoclButton(label: 'Aktivität', icon: Icons.add_rounded, variant: LoclButtonVariant.soft, onPressed: () => startMeetup(context, s))),
                  const SizedBox(width: 10),
                  Expanded(child: LoclButton(label: 'Einladen', icon: Icons.send_rounded, variant: LoclButtonVariant.soft, onPressed: () => inviteFriends(context, s))),
                ]),
                // Eine durchgehende Seite: leere Abschnitte werden einfach nicht gezeigt.
                if (_allEmpty(s)) ...[
                  const SizedBox(height: 18),
                  SoftCard(
                    color: LoclColors.cream,
                    onTap: () => LoclRoutes.postMoment(context, spot: s),
                    child: Row(children: [
                      Icon(Icons.photo_camera_outlined, color: LoclColors.grey),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Heute noch kein Moment hier. Bist du da?',
                            style: LoclType.text.copyWith(fontSize: 14, color: LoclColors.grey)),
                      ),
                    ]),
                  ),
                ],
                // 1) Jetzt hier: Live-Momente, wer gerade da ist, laufende Aktivitäten, wer gleich kommt.
                if (_hasNow(s)) ...[
                  _Heading('Jetzt hier'),
                  if (_moments.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    LiveWindow(spot: s, moments: _moments, now: store.now, onTap: () => LoclRoutes.moments(context, [s.id])),
                  ],
                  _hereNow(s),
                  if (_spotMeetups(s).isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(children: [
                      const Expanded(child: LoclSectionLabel('Aktivitäten')),
                      // Übersicht aller Aktivitäten hier, dort lässt sich auch eine starten.
                      TextButton(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MeetupsScreen(spot: s))),
                        child: Text('Alle', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
                      ),
                    ]),
                    for (final m in _spotMeetups(s).take(2))
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: MeetupCard(meetup: m, showSpot: false, width: null)),
                  ],
                  if (_plans.isNotEmpty || _coming > 0) ...[
                    const SizedBox(height: 18),
                    const LoclSectionLabel('Kommen später'),
                    const SizedBox(height: 8),
                    // Namen sehen nur Freunde (folgen sich gegenseitig), alle anderen nur die Zahl.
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
                          Expanded(child: Text('${p.$1.firstName} kommt um ${_hm(p.$2)}',
                              style: LoclType.textStrong.copyWith(fontWeight: FontWeight.w600, fontSize: 14))),
                        ]),
                      ),
                  ],
                ],
                // 2) Leute, die hier waren. Gruppen bekommen einen eigenen Abschnitt.
                if (_visits.isNotEmpty) ...[
                  _Heading('Leute'),
                  for (final v in _visits)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        personAvatarOf(v.person, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(v.quote == null ? '${v.person.firstName} war hier' : '${v.person.firstName}: „${v.quote}“',
                              style: LoclType.textStrong.copyWith(fontWeight: FontWeight.w600, fontSize: 14)),
                        ),
                      ]),
                    ),
                ],
                if (_groups.isNotEmpty) ...[
                  _Heading('Gruppen, die oft hier sind'),
                  for (final (g, n) in _groups)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GroupRow(
                        group: g,
                        subtitle: '${n == 1 ? '1 Mitglied war' : '$n Mitglieder waren'} schon hier',
                        trailing: store.isMember(g.id)
                            ? null
                            : LoclButton(
                                label: 'Beitreten', height: 34, variant: LoclButtonVariant.soft,
                                onPressed: () async {
                                  if (!await ensureSignedIn(context, reason: 'Melde dich an, um beizutreten.')) return;
                                  if (context.mounted) await context.store.toggleMember(g);
                                  if (mounted) setState(() {});
                                },
                              ),
                      ),
                    ),
                ],
                // 3) Events.
                if (_spotEvents(s).isNotEmpty) ...[
                  _Heading('Events'),
                  for (final e in _spotEvents(s))
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: EventCard(event: e, spot: s, going: store.isGoing(e.id), live: e.isLive(store.now))),
                ],
                // 4) Infos: Text, Öffnungszeiten (aufklappbar), Adresse, kleine Kontakt-Chips.
                _Heading('Infos'),
                if (info?.summary != null) ...[
                  Text(info!.summary!, style: LoclType.text.copyWith(fontSize: 15)),
                  const SizedBox(height: 10),
                ],
                if (_openStatus(info, hours) != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: hours.length == 7 ? () => setState(() => _hoursOpen = !_hoursOpen) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Icon(Icons.schedule_rounded, size: 18, color: LoclColors.grey),
                        const SizedBox(width: 10),
                        Expanded(child: _OpenText(status: _openStatus(info, hours)!)),
                        if (hours.length == 7)
                          Icon(_hoursOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: LoclColors.grey),
                      ]),
                    ),
                  ),
                if (_hoursOpen && hours.length == 7)
                  Padding(
                    padding: const EdgeInsets.only(left: 28, bottom: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (var i = 0; i < 7; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: Text(hours[i],
                              style: LoclType.meta.copyWith(
                                  fontSize: 13, color: LoclColors.ink,
                                  fontWeight: i == store.now.weekday - 1 ? FontWeight.w800 : FontWeight.w500)),
                        ),
                    ]),
                  ),
                if (info?.address != null || info?.shortAddress != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _route,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Icon(Icons.place_outlined, size: 18, color: LoclColors.grey),
                        const SizedBox(width: 10),
                        Expanded(child: Text(info!.address ?? info.shortAddress!, style: LoclType.text.copyWith(fontSize: 14))),
                      ]),
                    ),
                  ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _InfoChip(icon: Icons.directions_rounded, label: 'Route', onTap: _route),
                  if (info?.reservable == true || info?.website != null)
                    _InfoChip(
                      icon: info?.reservable == true ? Icons.event_available_rounded : Icons.language_rounded,
                      label: info?.reservable == true ? 'Reservieren' : 'Webseite',
                      onTap: () => launchUrl(Uri.parse(info!.website ?? info.mapsUri!), mode: LaunchMode.externalApplication),
                    ),
                  if (info?.phone != null)
                    _InfoChip(
                      icon: Icons.call_rounded, label: 'Anrufen',
                      onTap: () => launchUrl(Uri.parse('tel:${info!.phone!.replaceAll(' ', '')}')),
                    ),
                ]),
                const SizedBox(height: 20),
                const Center(child: GoogleAttribution()),
              ]),
            ),
          ),
        ]),
        // Einklappender Kopf: beim Scrollen wird der Titel zu einer kompakten Glas-Leiste.
        Positioned(
          left: 0, right: 0, top: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: _collapsed ? 1 : 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    height: MediaQuery.paddingOf(context).top + 64,
                    color: LoclColors.white.withValues(alpha: 0.82),
                    padding: EdgeInsets.fromLTRB(70, MediaQuery.paddingOf(context).top, 120, 0),
                    alignment: Alignment.centerLeft,
                    child: Text(_niceName(s.name), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: LoclType.textStrong.copyWith(fontSize: 17)),
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Row(children: [
              BackButtonRound(glass: !_collapsed),
              const Spacer(),
              RoundIconButton(
                icon: store.isSaved(s.id) ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                label: 'Zur Liste', glass: !_collapsed,
                onPressed: () => showAddToListSheet(context, s),
              ),
              const SizedBox(width: 8),
              RoundIconButton(
                icon: Icons.ios_share_rounded, label: 'Teilen', glass: !_collapsed,
                onPressed: () {
                  final live = LiveNow(store).present(s.id);
                  shareAsStory(
                    context,
                    title: 'Spot teilen',
                    fileName: 'dale-spot',
                    text: '${s.name} auf dale: https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(s.name)}&query_place_id=${s.placeId}',
                    card: StoryCard(
                      imageUrl: store.coverFor(s),
                      kicker: s.meta,
                      title: s.name,
                      subtitle: live > 0 ? '$live gerade da' : null,
                      cta: 'Komm vorbei · dale',
                    ),
                  );
                },
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}


class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: LoclColors.ink),
              const SizedBox(width: 6),
              Text(label, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
        ),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 10),
        child: Text(text, style: LoclType.heading.copyWith(fontSize: 20)),
      );
}

/// Dunkle Glas-Pille, damit Text auf jedem Foto lesbar bleibt.
class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: Colors.black.withValues(alpha: 0.38),
            child: child,
          ),
        ),
      );
}

class _OpenText extends StatelessWidget {
  const _OpenText({required this.status, this.onPhoto = false});
  final (bool, String) status;
  final bool onPhoto;
  @override
  Widget build(BuildContext context) {
    final (open, text) = status;
    final parts = text.split(' · ');
    final base = LoclType.meta.copyWith(fontSize: onPhoto ? 12 : 14, fontWeight: FontWeight.w700);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: parts.first, style: base.copyWith(color: open ? (onPhoto ? const Color(0xFF7CF0B4) : LoclColors.mint) : (onPhoto ? const Color(0xFFFF9C9C) : LoclColors.pink))),
        if (parts.length > 1) TextSpan(text: ' · ${parts.sublist(1).join(' · ')}', style: base.copyWith(color: onPhoto ? Colors.white : LoclColors.ink, fontWeight: FontWeight.w600)),
      ]),
      maxLines: 1, overflow: TextOverflow.ellipsis,
    );
  }
}
