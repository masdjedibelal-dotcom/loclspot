import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/list_media.dart' show MediaCredit;
import '../widgets/report_sheet.dart';

/// Vollbild-Ansicht der Momente, Spot für Spot. Antippen rechts = weiter,
/// links = zurück.
class MomentViewer extends StatefulWidget {
  const MomentViewer({super.key, required this.spotIds, this.start = 0});
  final List<String> spotIds;
  final int start;

  @override
  State<MomentViewer> createState() => _MomentViewerState();
}

class _MomentViewerState extends State<MomentViewer> {
  late int _spot = widget.start.clamp(0, widget.spotIds.length - 1);
  int _i = 0;
  VideoPlayerController? _video;
  final Map<String, (Map<String, int>, String?)> _reactions = {};
  final Set<String> _asked = {};

  // Belal 14.12.: statt sechs Emojis eine Leiste wie bei Insta: Antworten,
  // ein Herz, "Ich komm vorbei". Zahlen sieht niemand, nur die Person bekommt
  // Bescheid.
  static const _heart = '❤️';
  final _reply = TextEditingController();
  final Set<String> _coming = {};
  // Herzen, die nach einem Doppeltipp über das Bild fliegen.
  final List<(int, String, double)> _bursts = [];
  int _burstId = 0;

  void _burst(String e) {
    final id = ++_burstId;
    final x = 0.2 + (id * 0.37) % 0.6;
    setState(() => _bursts.add((id, e, x)));
    Future.delayed(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _bursts.removeWhere((b) => b.$1 == id));
    });
  }

  void _loadReactions(String momentId) {
    if (!context.store.signedIn || !_asked.add(momentId)) return;
    context.store.api.reactions([momentId]).then((r) {
      if (mounted) setState(() => _reactions.addAll(r));
    }).catchError((_) {});
  }

  Future<void> _react(LoclMoment m, String emoji) async {
    if (!await ensureSignedIn(context)) return;
    final cur = _reactions[m.id] ?? (<String, int>{}, null);
    final counts = Map<String, int>.from(cur.$1);
    final mine = cur.$2 == emoji ? null : emoji;
    if (mine != null) {
      HapticFeedback.mediumImpact();
      _burst(mine);
    }
    if (cur.$2 != null) counts[cur.$2!] = (counts[cur.$2!] ?? 1) - 1;
    if (mine != null) counts[mine] = (counts[mine] ?? 0) + 1;
    setState(() => _reactions[m.id] = (counts, mine));
    try {
      await context.store.api.react(m.id, mine);
    } catch (_) {
      if (mounted) setState(() => _reactions[m.id] = cur);
    }
  }

  List<LoclMoment> get _moments => context.store.momentsBySpot[widget.spotIds[_spot]] ?? const [];

  bool _prefetched = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prepareVideo();
    if (!_prefetched) {
      _prefetched = true;
      // Alle Reaktionen auf einmal laden, damit die Zahlen beim Durchtippen nicht nachspringen.
      final store = context.store;
      final ids = [for (final id in widget.spotIds) ...?store.momentsBySpot[id]?.map((m) => m.id)];
      if (store.signedIn && ids.isNotEmpty) {
        _asked.addAll(ids);
        store.api.reactions(ids).then((r) {
          if (mounted) setState(() => _reactions.addAll(r));
        }).catchError((_) {});
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _precacheAhead());
  }

  /// Die nächsten Fotos schon laden, damit beim Weitertippen nichts aufblitzt.
  void _precacheAhead() {
    if (!mounted) return;
    final store = context.store;
    final upcoming = <LoclMoment>[];
    for (var s = _spot; s < widget.spotIds.length && upcoming.length < 4; s++) {
      final list = store.momentsBySpot[widget.spotIds[s]] ?? const <LoclMoment>[];
      upcoming.addAll(list.skip(s == _spot ? _i : 0));
    }
    for (final m in upcoming.take(4)) {
      if (m.mediaUrl != null && !m.isVideo) precacheImage(NetworkImage(m.mediaUrl!), context).catchError((_) {});
    }
  }

  Future<void> _sendReply(LoclMoment m, String spotName) async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    if (!await ensureSignedIn(context)) return;
    FocusScope.of(context).unfocus();
    try {
      await context.store.api.sendDm(m.author.id, 'Zu deinem Moment bei $spotName: $text');
      _reply.clear();
      if (mounted) showLoclSnack(context, 'An ${m.author.firstName} gesendet.');
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  Future<void> _comeBy(LoclMoment m, LoclSpot spot) async {
    if (_coming.contains(m.id)) return;
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() => _coming.add(m.id));
    final km = spot.distanceKm ?? 1;
    final api = context.store.api;
    try {
      await api.planVisit(spot.id, DateTime.now().add(Duration(minutes: (km * 1000 / 80).ceil().clamp(5, 60))));
      await api.sendDm(m.author.id, 'Ich komm vorbei! Hab deinen Moment bei ${spot.hasName ? spot.name : 'dir'} gesehen.');
      if (mounted) showLoclSnack(context, '${m.author.firstName} weiß Bescheid.');
    } catch (e) {
      if (mounted) {
        setState(() => _coming.remove(m.id));
        showLoclSnack(context, errorText(e));
      }
    }
  }

  @override
  void dispose() {
    _reply.dispose();
    _video?.dispose();
    super.dispose();
  }

  void _prepareVideo() {
    final list = _moments;
    final m = list.isEmpty ? null : list[_i.clamp(0, list.length - 1)];
    if (m != null) context.store.markSeen(m.id);
    final url = m?.isVideo == true ? m!.mediaUrl : null;
    if (_video?.dataSource == url) return;
    _video?.dispose();
    _video = null;
    if (url == null) return;
    final c = VideoPlayerController.networkUrl(Uri.parse(url));
    _video = c;
    c.initialize().then((_) {
      if (!mounted || _video != c) return;
      c.setLooping(true);
      c.play();
      setState(() {});
    });
  }

  void _next() {
    if (_i + 1 < _moments.length) {
      setState(() => _i++);
    } else if (_spot + 1 < widget.spotIds.length) {
      setState(() {
        _spot++;
        _i = 0;
      });
    } else {
      Navigator.of(context).maybePop();
      return;
    }
    _prepareVideo();
    _precacheAhead();
  }

  void _prev() {
    if (_i > 0) {
      setState(() => _i--);
    } else if (_spot > 0) {
      setState(() {
        _spot--;
        _i = 0;
      });
    }
    _prepareVideo();
  }

  Future<void> _menu(LoclMoment m) async {
    final store = context.store;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (m.credit != null)
            ListTile(
                leading: const Icon(Icons.info_outline_rounded), title: const Text('Bildnachweis'), subtitle: Text(m.credit!), onTap: () => Navigator.pop(c)),
          ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Moment melden'), onTap: () => Navigator.pop(c, 'report')),
          ListTile(leading: const Icon(Icons.block_rounded), title: Text('${m.author.firstName} blockieren'), onTap: () => Navigator.pop(c, 'block')),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'report') return reportContent(context, type: 'moment', id: m.id, what: 'Moment');
    if (!await ensureSignedIn(context)) return;
    try {
      {
        await store.api.block(m.author.id);
        await store.refreshNearby();
        if (mounted) showLoclSnack(context, '${m.author.firstName} ist blockiert.');
      }
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final spot = store.spot(widget.spotIds[_spot]);
    final list = _moments;
    if (spot == null || list.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFF111111),
        body: Center(
            child: TextButton(onPressed: () => Navigator.pop(context), child: Text('Keine Momente mehr', style: TextStyle(color: LoclColors.pureWhite)))),
      );
    }
    if (!spot.hasName) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureInfo([spot]));
    final m = list[_i.clamp(0, list.length - 1)];
    final hasPhoto = m.mediaUrl != null && !m.isVideo;
    final fg = m.mediaUrl != null ? LoclColors.pureWhite : spot.mood.onColor;
    final top = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      body: Stack(fit: StackFit.expand, children: [
        // Ruhige dunkle Fläche statt Farbe, solange das Foto lädt.
        Container(color: m.mediaUrl != null ? const Color(0xFF1B1B1F) : spot.mood.color),
        if (hasPhoto)
          Image.network(
            m.mediaUrl!,
            key: ValueKey(m.id),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            frameBuilder: (_, child, frame, sync) =>
                sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 160), child: child),
            errorBuilder: (_, __, ___) => const SizedBox(),
          ),
        if (m.isVideo && _video?.value.isInitialized == true)
          FittedBox(fit: BoxFit.cover, child: SizedBox(width: _video!.value.size.width, height: _video!.value.size.height, child: VideoPlayer(_video!))),
        if (m.mediaUrl == null)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(store.signedIn ? 'Moment wird geladen …' : 'Melde dich an, um mitzumachen.',
                  textAlign: TextAlign.center, style: LoclType.heading.copyWith(color: fg)),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x80111111), Color(0x00111111), Color(0x00111111), Color(0xCC111111)],
              stops: [0, 0.22, 0.55, 1],
            ),
          ),
        ),
        Row(children: [
          Expanded(
              flex: 35,
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque, onTap: _prev, child: Semantics(button: true, label: 'Vorheriger Moment', child: const SizedBox.expand()))),
          Expanded(
              flex: 65,
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _next,
                  onDoubleTap: () => _reactions[m.id]?.$2 == _heart ? _burst(_heart) : _react(m, _heart),
                  child: Semantics(button: true, label: 'Nächster Moment', child: const SizedBox.expand()))),
        ]),
        for (final b in _bursts)
          Positioned.fill(
            key: ValueKey('burst_${b.$1}'),
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (_, t, __) => Align(
                  alignment: Alignment(b.$3 * 2 - 1, 0.6 - t * 1.1),
                  child: Opacity(
                    opacity: t < 0.7 ? 1 : (1 - t) / 0.3,
                    child: Transform.rotate(
                      angle: (b.$1.isEven ? 1 : -1) * 0.25 * t,
                      child: Transform.scale(
                          scale: 0.6 + 1.4 * Curves.elasticOut.transform(t.clamp(0, 1)), child: Icon(Icons.favorite_rounded, size: 84, color: LoclColors.pink)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 14,
          right: 14,
          top: top + 8,
          child: Column(children: [
            Row(children: [
              for (var k = 0; k < list.length; k++) ...[
                if (k > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: k <= _i ? LoclColors.pureWhite : LoclColors.pureWhite.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 10),
            Row(children: [
              // Wie bei Instagram/TikTok: Person oben links, Ort darunter.
              GestureDetector(onTap: () => LoclRoutes.person(context, m.author), child: personAvatarOf(m.author, size: 38)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  GestureDetector(
                    onTap: () => LoclRoutes.person(context, m.author),
                    child: Row(children: [
                      Flexible(
                          child: Text(m.author.firstName,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(color: LoclColors.pureWhite, fontSize: 15))),
                      const SizedBox(width: 6),
                      Text(m.agoText(store.now), style: LoclType.meta.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.8), fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
              IconButton(
                tooltip: 'Mehr',
                onPressed: () => _menu(m),
                icon: Icon(Icons.more_horiz_rounded, color: LoclColors.pureWhite),
              ),
              IconButton(
                tooltip: 'Schließen',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Icon(Icons.close_rounded, color: LoclColors.pureWhite),
              ),
            ]),
          ]),
        ),
        // Text direkt aufs Bild, darunter der Ort zum Hingehen.
        Positioned(
          left: 16,
          right: 16,
          bottom: MediaQuery.paddingOf(context).bottom + 12,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.caption != null && m.caption!.trim().isNotEmpty)
              Text(m.caption!,
                  style: LoclType.textStrong.copyWith(
                    color: LoclColors.pureWhite,
                    fontSize: 18,
                    height: 1.3,
                    shadows: const [Shadow(color: Color(0x99000000), blurRadius: 8)],
                  )),
            // Bildnachweis (CC-Lizenz) nur als kleines "i", Text auf Antippen.
            if (m.credit != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: MediaCredit(m.credit!, light: true),
              ),
            const SizedBox(height: 10),
            // Ort mit Weg, Tipp öffnet den Spot.
            GestureDetector(
              onTap: () => LoclRoutes.spot(context, spot),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                DaleIcon(DaleIcons.place, size: 16, color: LoclColors.pureWhite),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    [if (spot.hasName) spot.name else 'Zum Spot', if (spot.distanceKm != null) reachText(spot.distanceKm)].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.textStrong.copyWith(color: LoclColors.pureWhite, fontSize: 14, shadows: const [Shadow(color: Color(0x99000000), blurRadius: 6)]),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: LoclColors.pureWhite),
              ]),
            ),
            if (m.author.id != store.userId) ...[
              const SizedBox(height: 12),
              Builder(builder: (_) {
                _loadReactions(m.id);
                final liked = _reactions[m.id]?.$2 == _heart;
                final coming = _coming.contains(m.id);
                return Row(children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: TextField(
                        controller: _reply,
                        style: LoclType.text.copyWith(color: LoclColors.pureWhite, fontSize: 15),
                        cursorColor: LoclColors.pureWhite,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendReply(m, spot.hasName ? spot.name : 'dir'),
                        decoration: InputDecoration(
                          hintText: 'Antworten an ${m.author.firstName} …',
                          hintStyle: LoclType.text.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.75), fontSize: 15),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                          filled: true,
                          fillColor: const Color(0x22FFFFFF),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: Color(0x99FFFFFF))),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: Color(0xFFFFFFFF))),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Semantics(
                    button: true,
                    selected: liked,
                    label: liked ? 'Herz entfernen' : 'Herz geben',
                    child: IconButton(
                      onPressed: () => _react(m, _heart),
                      icon: AnimatedScale(
                        scale: liked ? 1.15 : 1,
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.elasticOut,
                        child: Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 30, color: liked ? LoclColors.pink : LoclColors.pureWhite),
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: coming ? 'Du kommst vorbei' : 'Ich komm vorbei',
                    child: GestureDetector(
                      onTap: () => _comeBy(m, spot),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: coming ? LoclColors.pink : LoclColors.pureWhite, borderRadius: BorderRadius.circular(999)),
                        child: joinPop(
                          coming,
                          Text(coming ? 'Komme ✓' : 'Ich komm vorbei',
                              key: ValueKey(coming),
                              style: LoclType.textStrong.copyWith(fontSize: 14, color: coming ? LoclColors.pureWhite : const Color(0xFF111111))),
                        ),
                      ),
                    ),
                  ),
                ]);
              }),
            ],
          ]),
        ),
      ]),
    );
  }
}
