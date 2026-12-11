import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/add_to_list_sheet.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/create_event_sheet.dart';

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
    ]);
    if (!mounted) return;
    setState(() {
      _full = results[0] as PlaceInfo?;
      _moments = results[1] as List<LoclMoment>;
      _events = results[2] as List<LoclEvent>;
      _visits = results[3] as List<SpotVisit>;
      _live = (results[4] as Map<String, int>)[s.id] ?? 0;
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
      if (info?.rating != null) '${info!.rating!.toStringAsFixed(1).replaceAll('.', ',')} bei Google (${info.ratingCount ?? 0})',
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
                const SizedBox(height: 18),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  LoclChip(
                    label: store.hasVisited(s.id) ? 'Ich war hier ✓' : 'Ich war hier',
                    selected: store.hasVisited(s.id), color: LoclColors.mint, onTap: _visited,
                  ),
                  LoclChip(label: 'Zur Liste', onTap: () => showAddToListSheet(context, s)),
                  if (info?.website != null)
                    LoclChip(label: 'Webseite', onTap: () => launchUrl(Uri.parse(info!.website!), mode: LaunchMode.externalApplication)),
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
                  text: '${s.name} auf locl: https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(s.name)}&query_place_id=${s.placeId}',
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
                  : LoclButton(label: 'Event planen', icon: Icons.add_rounded, onPressed: () => showCreateEventSheet(context, s)),
            ),
          ]),
        ),
      ]),
    );
  }
}
