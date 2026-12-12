import 'dart:async';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/add_to_list_sheet.dart';
import '../widgets/auth_gate.dart';
import '../widgets/badges_view.dart';
import '../widgets/cards.dart';
import '../widgets/live_window.dart';
import '../widgets/meetup_card.dart';
import '../widgets/common.dart';
import '../widgets/text_prompt.dart';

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
  String _tab = 'Jetzt';
  List<SpotQuestion> _questions = [];
  bool _checkedIn = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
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
      store.signedIn ? store.api.questionsForSpot(s.id).catchError((_) => <SpotQuestion>[]) : Future.value(<SpotQuestion>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _full = results[0] as PlaceInfo?;
      _moments = results[1] as List<LoclMoment>;
      _events = results[2] as List<LoclEvent>;
      _visits = results[3] as List<SpotVisit>;
      final stats = results[4] as (int, int);
      _live = stats.$1;
      _coming = stats.$2;
      _plans = results[5] as List<(LoclPerson, DateTime)>;
      _questions = results[6] as List<SpotQuestion>;
      _loading = false;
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
      await context.store.api.checkIn(widget.spot.id);
      unawaited(context.store.markActive());
      if (!mounted) return;
      setState(() { _checkedIn = true; _live += 1; });
      showLoclSnack(context, 'Eingecheckt. Deine Freunde sehen, dass du hier bist.');
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    }
  }

  Future<void> _ask() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Leuten vor Ort eine Frage zu stellen.')) return;
    if (!mounted) return;
    final r = await showTextPrompt(context, title: 'Frag die Leute vor Ort', label: 'Deine Frage',
        hint: 'Ist es gerade voll? Gibt es noch Plätze draußen?', action: 'Fragen', maxLength: 200);
    if (r == null || r.$1.length < 3 || !mounted) return;
    final store = context.store;
    try {
      await store.api.askQuestion(widget.spot.id, r.$1);
      final q = await store.api.questionsForSpot(widget.spot.id);
      if (!mounted) return;
      setState(() => _questions = q);
      showLoclSnack(context, 'Gefragt. Wer gerade hier ist, kann antworten.');
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    }
  }

  Future<void> _answer(SpotQuestion q) async {
    if (!_checkedIn) {
      showLoclSnack(context, 'Antworten kann nur, wer gerade hier eingecheckt ist.');
      return;
    }
    final r = await showTextPrompt(context, title: q.body, label: 'Deine Antwort', action: 'Antworten', maxLength: 200);
    if (r == null || !mounted) return;
    final store = context.store;
    try {
      await store.api.answerQuestion(q.id, r.$1);
      final list = await store.api.questionsForSpot(widget.spot.id);
      if (mounted) setState(() => _questions = list);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Antworten geht nur, wenn du in den letzten 2 Stunden hier eingecheckt hast.');
    }
  }

  Widget _questionsSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 18),
        Row(children: [
          const Expanded(child: LoclSectionLabel('Frag vor Ort')),
          GestureDetector(
            onTap: _ask,
            child: Text('+ Frage stellen', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
          ),
        ]),
        const SizedBox(height: 8),
        if (_questions.isEmpty)
          Text(_live > 0 ? 'Gerade sind Leute hier. Frag, wie es ist.' : 'Frag, ob es voll ist oder sich lohnt. Wer hier eincheckt, sieht deine Frage.',
              style: LoclType.meta.copyWith(color: LoclColors.grey)),
        for (final q in _questions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SoftCard(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  personAvatarOf(q.person, size: 26),
                  const SizedBox(width: 8),
                  Expanded(child: Text(q.body, style: LoclType.textStrong.copyWith(fontSize: 14))),
                  LevelBadge(person: q.person),
                ]),
                for (final a in q.answers)
                  Padding(
                    padding: const EdgeInsets.only(left: 34, top: 8),
                    child: Row(children: [
                      personAvatarOf(a.$1, size: 22),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${a.$1.firstName}: ${a.$2}', style: LoclType.text.copyWith(fontSize: 14))),
                      LevelBadge(person: a.$1),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 34, top: 8),
                  child: GestureDetector(
                    onTap: () => _answer(q),
                    child: Text(_checkedIn ? 'Antworten' : 'Antworten, wenn du hier bist',
                        style: LoclType.meta.copyWith(color: _checkedIn ? LoclColors.pink : LoclColors.grey, fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
            ),
          ),
      ]);

  String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _visited() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Orte abzuhaken.')) return;
    if (!mounted) return;
    final store = context.store;
    try {
      await store.toggleVisited(widget.spot.id);
      if (mounted) showLoclSnack(context, store.hasVisited(widget.spot.id) ? 'Abgehakt: du warst hier.' : 'Entfernt.');
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = widget.spot;
    final info = _full ?? s.info;
    final photo = info?.photos.isNotEmpty == true ? info!.photos.first : null;
    final hours = info?.hours ?? const <String>[];
    final todayLine = hours.length == 7 ? hours[store.now.weekday - 1] : null;
    final today = todayLine?.contains(':') == true ? todayLine!.substring(todayLine.indexOf(':') + 1).trim() : null;
    final facts = <String>[
      s.categoryLabel,
      if (s.distanceText.isNotEmpty) s.distanceText,
      if (info?.openNow != null) info!.openNow! ? 'jetzt offen' : 'gerade zu',
      if (store.isTopSpot(s)) 'Top bei dale',
    ];

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          // Vollbild-Titelbild, Name und Fakten liegen direkt auf dem Bild.
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.6,
            child: Stack(fit: StackFit.expand, children: [
              Container(color: s.mood.color),
              if ((photo?.url ?? store.coverFor(s)) != null)
                Image.network(photo?.url ?? store.coverFor(s)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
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
                  if (_live > 0) ...[LivePill(count: _live), const SizedBox(height: 10)],
                  Text(s.name, style: LoclType.title.copyWith(fontSize: 34, color: Colors.white, height: 1.02)),
                  const SizedBox(height: 6),
                  Text(facts.join(' · '), style: LoclType.meta.copyWith(fontSize: 14, color: Colors.white.withValues(alpha: 0.9))),
                  if (today != null)
                    Text('Heute $today', style: LoclType.meta.copyWith(fontSize: 14, color: Colors.white.withValues(alpha: 0.9))),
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
                Row(children: [
                  Expanded(child: LoclButton(label: 'Leute suchen', icon: Icons.group_add_rounded, variant: LoclButtonVariant.dark, onPressed: () => startMeetup(context, s))),
                  if (_near) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: LoclButton(label: _checkedIn ? 'Du bist hier' : 'Ich bin hier', icon: _checkedIn ? Icons.check_rounded : Icons.where_to_vote_rounded, onPressed: _checkedIn ? null : _checkIn),
                    ),
                  ],
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  if (info?.reservable == true || info?.website != null)
                    _ContactAction(
                      icon: info?.reservable == true ? Icons.event_available_rounded : Icons.language_rounded,
                      label: info?.reservable == true ? 'Reservieren' : 'Webseite',
                      onTap: () => launchUrl(Uri.parse(info!.website ?? info.mapsUri!), mode: LaunchMode.externalApplication),
                    ),
                  if (info?.phone != null)
                    _ContactAction(
                      icon: Icons.call_rounded, label: 'Anrufen',
                      onTap: () => launchUrl(Uri.parse('tel:${info!.phone!.replaceAll(' ', '')}')),
                    ),
                  _ContactAction(icon: Icons.directions_rounded, label: 'Route', onTap: _route),
                  _ContactAction(
                    icon: store.hasVisited(s.id) ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
                    label: store.hasVisited(s.id) ? 'Warst hier' : 'War hier', onTap: _visited,
                  ),
                  _ContactAction(icon: Icons.add_rounded, label: 'Leute suchen', onTap: () => startMeetup(context, s)),
                ]),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
                  child: Row(children: [
                    for (final t in const ['Jetzt', 'Leute', 'Infos'])
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _tab = t),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _tab == t ? LoclColors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: _tab == t ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)] : null,
                            ),
                            alignment: Alignment.center,
                            child: Text(t, style: LoclType.textStrong.copyWith(fontSize: 14, color: _tab == t ? LoclColors.ink : LoclColors.grey)),
                          ),
                        ),
                      ),
                  ]),
                ),
                if (_tab == 'Jetzt') ...[
                  const SizedBox(height: 16),
                  if (_moments.isNotEmpty)
                    LiveWindow(spot: s, moments: _moments, now: store.now, onTap: () => LoclRoutes.moments(context, [s.id]))
                  else
                    SoftCard(
                      onTap: () => LoclRoutes.postMoment(context, spot: s),
                      child: Row(children: [
                        const Icon(Icons.photo_camera_outlined, color: LoclColors.pink),
                        const SizedBox(width: 12),
                        Expanded(child: Text('Noch kein Moment heute. Bist du hier? Zeig, wie es gerade aussieht.', style: LoclType.text.copyWith(fontSize: 14))),
                      ]),
                    ),
                  _hereNow(s),
                  // Offizielle Events und Gesuche von Leuten bewusst getrennt.
                  if (store.events.any((e) => e.spotId == s.id)) ...[
                    const SizedBox(height: 18),
                    const LoclSectionLabel('★ Events hier'),
                    const SizedBox(height: 8),
                    for (final e in store.events.where((e) => e.spotId == s.id).take(3))
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: EventCard(event: e, spot: s, going: store.isGoing(e.id), live: e.isLive(store.now))),
                  ],
                  const SizedBox(height: 18),
                  Row(children: [
                    const Expanded(child: LoclSectionLabel('Leute gesucht')),
                    TextButton(
                      onPressed: () => startMeetup(context, s),
                      child: Text('+ Leute suchen', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
                    ),
                  ]),
                  if (store.meetups.where((m) => m.spotId == s.id).isEmpty)
                    Text('Noch niemand sucht hier Leute. Such Mitspieler oder Begleitung, z. B. für Tennis, ein Bier oder einen Spaziergang.', style: LoclType.meta.copyWith(fontSize: 14))
                  else
                    for (final m in store.meetups.where((m) => m.spotId == s.id))
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: MeetupCard(meetup: m, showSpot: false, width: null)),
                  if (_plans.isNotEmpty || _coming > 0) ...[
                    const SizedBox(height: 18),
                    const LoclSectionLabel('Kommen gleich'),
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
                if (_tab == 'Leute') ...[
                  if (!_loading) _questionsSection(),
                  const SizedBox(height: 18),
                  const LoclSectionLabel('Deine Leute waren hier'),
                  const SizedBox(height: 8),
                  if (_visits.isEmpty)
                    Text('Noch niemand, dem du folgst.', style: LoclType.meta.copyWith(fontSize: 14)),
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
                if (_tab == 'Infos') ...[
                  if (info?.summary != null) ...[
                    const SizedBox(height: 16),
                    Text(info!.summary!, style: LoclType.text.copyWith(fontSize: 15)),
                  ],
                  if (info?.address != null || info?.shortAddress != null) ...[
                    const SizedBox(height: 12),
                    Text(info!.address ?? info.shortAddress!, style: LoclType.meta.copyWith(fontSize: 14)),
                  ],
                  const SizedBox(height: 18),
                  const LoclSectionLabel('Events hier'),
                  const SizedBox(height: 8),
                  if (_events.isEmpty && !_loading)
                    Text('Noch nichts geplant.', style: LoclType.meta.copyWith(fontSize: 14))
                  else
                    for (final e in _events)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: EventCard(event: e, spot: s, live: e.isLive(store.now), going: store.isGoing(e.id)),
                      ),
                  if (info?.hours.isNotEmpty == true) ...[
                    const SizedBox(height: 18),
                    const LoclSectionLabel('Öffnungszeiten'),
                    const SizedBox(height: 6),
                    for (final h in info!.hours) Text(h, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
                  ],
                ],
                const SizedBox(height: 16),
                const GoogleAttribution(),
              ]),
            ),
          ),
        ]),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Row(children: [
              const BackButtonRound(glass: true),
              const Spacer(),
              RoundIconButton(
                icon: store.isSaved(s.id) ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                label: 'Zur Liste', glass: true,
                onPressed: () => showAddToListSheet(context, s),
              ),
              const SizedBox(width: 8),
              RoundIconButton(
                icon: Icons.ios_share_rounded, label: 'Teilen', glass: true,
                onPressed: () => SharePlus.instance.share(ShareParams(
                  text: '${s.name} auf dale: https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(s.name)}&query_place_id=${s.placeId}',
                )),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}


class _ContactAction extends StatelessWidget {
  const _ContactAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: LoclColors.lilac,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(children: [
                  Icon(icon, color: LoclColors.pink),
                  const SizedBox(height: 4),
                  Text(label, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        ),
      );
}
