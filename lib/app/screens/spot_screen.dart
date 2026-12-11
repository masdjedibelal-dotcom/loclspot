import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/add_to_list_sheet.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/live_window.dart';
import '../widgets/meetup_card.dart';
import '../widgets/common.dart';
import '../widgets/create_event_sheet.dart';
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
  List<(LoclPerson, DateTime)> _plans = [];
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
      store.api.liveCounts([s.id]).catchError((_) => <String, int>{}),
      store.signedIn ? store.api.plansForSpot(s.id).catchError((_) => <(LoclPerson, DateTime)>[]) : Future.value(<(LoclPerson, DateTime)>[]),
      store.signedIn ? store.api.questionsForSpot(s.id).catchError((_) => <SpotQuestion>[]) : Future.value(<SpotQuestion>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _full = results[0] as PlaceInfo?;
      _moments = results[1] as List<LoclMoment>;
      _events = results[2] as List<LoclEvent>;
      _visits = results[3] as List<SpotVisit>;
      _live = (results[4] as Map<String, int>)[s.id] ?? 0;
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

  Future<void> _checkIn() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um einzuchecken.')) return;
    if (!mounted) return;
    try {
      await context.store.api.checkIn(widget.spot.id);
      if (!mounted) return;
      setState(() { _checkedIn = true; _live += 1; });
      showLoclSnack(context, 'Eingecheckt. Deine Freunde sehen, dass du hier bist.');
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    }
  }

  Future<void> _comingBy() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, damit andere sehen, dass du kommst.')) return;
    if (!mounted) return;
    final now = DateTime.now();
    final pick = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('Wann bist du da?', style: LoclType.heading)),
          for (final m in [15, 30, 60, 120])
            ListTile(
              title: Text(m < 60 ? 'In $m Minuten' : (m == 60 ? 'In einer Stunde' : 'In zwei Stunden'), style: LoclType.textStrong),
              onTap: () => Navigator.pop(c, m),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    final at = now.add(Duration(minutes: pick));
    try {
      await context.store.api.planVisit(widget.spot.id, at);
      if (!mounted) return;
      final me = context.store.me;
      setState(() {
        _plans = [if (me != null) (me, at), ..._plans.where((p) => p.$1.id != me?.id)];
      });
      showLoclSnack(context, 'Alles klar. Freunde sehen, dass du um ${_hm(at)} kommst.');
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
                  if (q.person.isDemo) const DemoBadge(),
                ]),
                for (final a in q.answers)
                  Padding(
                    padding: const EdgeInsets.only(left: 34, top: 8),
                    child: Row(children: [
                      personAvatarOf(a.$1, size: 22),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${a.$1.firstName}: ${a.$2}', style: LoclType.text.copyWith(fontSize: 14))),
                      if (a.$1.isDemo) const DemoBadge(),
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
          Stack(children: [
            SpotHero(spot: s, imageUrl: photo?.url, height: 320),
            if (photo?.by != null)
              Positioned(
                right: 10, bottom: 40,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(999)),
                  child: Text('Foto: ${photo!.by}', style: LoclType.meta.copyWith(color: LoclColors.white, fontSize: 11)),
                ),
              ),
          ]),
          Transform.translate(
            offset: const Offset(0, -28),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 120),
              decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, style: LoclType.title.copyWith(fontSize: 32)),
                const SizedBox(height: 6),
                Text(facts.join(' · '), style: LoclType.meta.copyWith(fontSize: 14)),
                if (_live > 0) ...[
                  const SizedBox(height: 8),
                  LivePill(count: _live),
                ],
                if (info?.address != null || info?.shortAddress != null) ...[
                  const SizedBox(height: 2),
                  Text(info!.address ?? info.shortAddress!, style: LoclType.meta.copyWith(fontSize: 14)),
                ],
                if (info?.summary != null) ...[
                  const SizedBox(height: 10),
                  Text(info!.summary!, style: LoclType.text.copyWith(fontSize: 15)),
                ],
                if (_moments.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  LiveWindow(spot: s, moments: _moments, now: store.now, onTap: () => LoclRoutes.moments(context, [s.id])),
                ],
                const SizedBox(height: 18),
                Row(children: [
                  const Expanded(child: LoclSectionLabel('Momente · letzte 24 Std')),
                  Text('${_moments.length} live', style: LoclType.meta),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  height: 112,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final m in _moments)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => LoclRoutes.moments(context, [s.id]),
                          child: Container(
                            width: 82,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: s.mood.color, borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: LoclColors.pink, width: 3),
                            ),
                            child: Stack(fit: StackFit.expand, children: [
                              if (m.mediaUrl != null && !m.isVideo) Image.network(m.mediaUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                              Positioned(left: 5, bottom: 5, child: personAvatarOf(m.author, size: 26)),
                            ]),
                          ),
                        ),
                      ),
                    Semantics(
                      button: true, label: 'Moment posten, nur vor Ort',
                      child: GestureDetector(
                        onTap: () => LoclRoutes.postMoment(context, spot: s),
                        child: Container(
                          width: 82,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: LoclColors.line, width: 2.5)),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            const Icon(Icons.photo_camera_outlined, color: LoclColors.pink),
                            const SizedBox(height: 4),
                            Text('Nur vor Ort', textAlign: TextAlign.center, style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800, fontSize: 11)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 18),
                Row(children: [
                  const Expanded(child: LoclSectionLabel('Wer kommt mit?')),
                  TextButton(
                    onPressed: () => startMeetup(context, s),
                    child: Text('Treffen starten', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
                  ),
                ]),
                if (store.meetups.where((m) => m.spotId == s.id).isEmpty)
                  Text('Allein unterwegs? Starte ein Treffen, Leute in der Nähe können zusagen.', style: LoclType.meta.copyWith(fontSize: 14))
                else
                  for (final m in store.meetups.where((m) => m.spotId == s.id))
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: MeetupCard(meetup: m, showSpot: false, width: null)),
                const SizedBox(height: 18),
                const LoclSectionLabel('Events hier'),
                const SizedBox(height: 8),
                if (_events.isEmpty && !_loading)
                  Text('Noch nichts geplant. Plan doch was!', style: LoclType.meta.copyWith(fontSize: 14))
                else
                  for (final e in _events)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: EventCard(event: e, spot: s, live: e.isLive(store.now), going: store.isGoing(e.id)),
                    ),
                if (_plans.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const LoclSectionLabel('Kommen gleich'),
                  const SizedBox(height: 8),
                  for (final p in _plans)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        personAvatarOf(p.$1, size: 34),
                        const SizedBox(width: 10),
                        Expanded(child: Text('${p.$1.firstName} kommt um ${_hm(p.$2)}',
                            style: LoclType.textStrong.copyWith(fontWeight: FontWeight.w600, fontSize: 14))),
                        if (p.$1.isDemo) const DemoBadge(),
                      ]),
                    ),
                ],
                if (!_loading) _questionsSection(),
                if (_visits.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const LoclSectionLabel('Deine Leute waren hier'),
                  const SizedBox(height: 8),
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
                if (info != null && (info.website != null || info.phone != null || info.mapsUri != null)) ...[
                  const SizedBox(height: 18),
                  Row(children: [
                    if (info.reservable == true || info.website != null)
                      _ContactAction(
                        icon: Icons.event_available_rounded,
                        label: info.reservable == true ? 'Reservieren' : 'Webseite',
                        onTap: () => launchUrl(Uri.parse(info.website ?? info.mapsUri!), mode: LaunchMode.externalApplication),
                      ),
                    if (info.phone != null)
                      _ContactAction(
                        icon: Icons.call_rounded, label: 'Anrufen',
                        onTap: () => launchUrl(Uri.parse('tel:${info.phone!.replaceAll(' ', '')}')),
                      ),
                    if (info.reservable == true && info.website != null)
                      _ContactAction(
                        icon: Icons.language_rounded, label: 'Webseite',
                        onTap: () => launchUrl(Uri.parse(info.website!), mode: LaunchMode.externalApplication),
                      ),
                    _ContactAction(icon: Icons.directions_rounded, label: 'Route', onTap: _route),
                  ]),
                ],
                const SizedBox(height: 18),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  LoclChip(
                    label: store.hasVisited(s.id) ? 'Ich war hier ✓' : 'Ich war hier',
                    selected: store.hasVisited(s.id), color: LoclColors.mint, onTap: _visited,
                  ),
                  LoclChip(label: 'Zur Liste', onTap: () => showAddToListSheet(context, s)),
                  LoclChip(label: 'Event planen', onTap: () => showCreateEventSheet(context, s)),
                ]),
                if (info?.hours.isNotEmpty == true) ...[
                  const SizedBox(height: 18),
                  const LoclSectionLabel('Öffnungszeiten'),
                  const SizedBox(height: 6),
                  for (final h in info!.hours) Text(h, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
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
        Positioned(
          left: 16, right: 16, bottom: MediaQuery.paddingOf(context).bottom + 16,
          child: Row(children: [
            Expanded(child: LoclButton(label: 'Route', icon: Icons.directions_walk_rounded, variant: LoclButtonVariant.dark, onPressed: _route)),
            const SizedBox(width: 10),
            Expanded(
              child: _near
                  ? LoclButton(label: _checkedIn ? 'Du bist hier' : 'Ich bin hier', icon: _checkedIn ? Icons.check_rounded : Icons.where_to_vote_rounded, onPressed: _checkedIn ? null : _checkIn)
                  : LoclButton(label: 'Ich komm vorbei', icon: Icons.directions_run_rounded, onPressed: _comingBy),
            ),
          ]),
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
