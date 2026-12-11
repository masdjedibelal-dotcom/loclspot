import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/badges_view.dart';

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

  static const _emojis = ['🔥', '😍', '👀', '🙌', '🥳', '😂'];
  // Sticker, die nach einer Reaktion groß über das Bild fliegen.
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
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um zu reagieren.')) return;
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prepareVideo();
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  void _prepareVideo() {
    final list = _moments;
    final m = list.isEmpty ? null : list[_i.clamp(0, list.length - 1)];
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
          ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Moment melden'), onTap: () => Navigator.pop(c, 'report')),
          ListTile(leading: const Icon(Icons.block_rounded), title: Text('${m.author.firstName} blockieren'), onTap: () => Navigator.pop(c, 'block')),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Inhalte zu melden.')) return;
    try {
      if (choice == 'report') {
        await store.api.report('moment', m.id, 'Gemeldet in der App');
        if (mounted) showLoclSnack(context, 'Danke, wir schauen uns das an.');
      } else {
        await store.api.block(m.author.id);
        await store.refreshNearby();
        if (mounted) showLoclSnack(context, '${m.author.firstName} ist blockiert.');
      }
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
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
        body: Center(child: TextButton(onPressed: () => Navigator.pop(context), child: Text('Keine Momente mehr', style: TextStyle(color: LoclColors.pureWhite)))),
      );
    }
    final m = list[_i.clamp(0, list.length - 1)];
    final hasPhoto = m.mediaUrl != null && !m.isVideo;
    final fg = m.mediaUrl != null ? LoclColors.pureWhite : spot.mood.onColor;
    final top = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      body: Stack(fit: StackFit.expand, children: [
        Container(color: spot.mood.color),
        if (hasPhoto) Image.network(m.mediaUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
        if (m.isVideo && _video?.value.isInitialized == true)
          FittedBox(fit: BoxFit.cover, child: SizedBox(width: _video!.value.size.width, height: _video!.value.size.height, child: VideoPlayer(_video!))),
        if (m.mediaUrl == null)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(store.signedIn ? 'Moment wird geladen …' : 'Melde dich an, um Fotos und Videos zu sehen.',
                  textAlign: TextAlign.center, style: LoclType.heading.copyWith(color: fg)),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0x66111111), Color(0x00111111), Color(0x00111111), Color(0x99111111)],
              stops: [0, 0.2, 0.6, 1],
            ),
          ),
        ),
        Row(children: [
          Expanded(flex: 35, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _prev, child: Semantics(button: true, label: 'Vorheriger Moment', child: const SizedBox.expand()))),
          Expanded(flex: 65, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _next, onDoubleTap: () => _react(m, '🔥'), child: Semantics(button: true, label: 'Nächster Moment', child: const SizedBox.expand()))),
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
                      child: Transform.scale(scale: 0.6 + 1.4 * Curves.elasticOut.transform(t.clamp(0, 1)), child: Text(b.$2, style: const TextStyle(fontSize: 64))),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 14, right: 14, top: top + 8,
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
              Expanded(
                child: GestureDetector(
                  onTap: () => LoclRoutes.spot(context, spot),
                  child: Row(children: [
                    Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(15)),
                      child: Icon(Icons.place_outlined, color: LoclColors.ink),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(spot.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(color: LoclColors.pureWhite)),
                        Text('${spot.meta} · ${m.leftText(store.now)}', maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: LoclType.meta.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.9))),
                      ]),
                    ),
                  ]),
                ),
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
        Positioned(
          left: 14, right: 14, bottom: MediaQuery.paddingOf(context).bottom + 16,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
              decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                GestureDetector(onTap: () => LoclRoutes.person(context, m.author), child: personAvatarOf(m.author, size: 40)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text('${m.author.firstName} · ${m.agoText(store.now)}, vor Ort', overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800))),
                      Padding(padding: const EdgeInsets.only(left: 6), child: LevelBadge(person: m.author)),
                    ]),
                    if (m.caption != null) Text(m.caption!, style: LoclType.textStrong.copyWith(fontWeight: FontWeight.w600)),
                    if (m.credit != null) Text(m.credit!, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 10)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Builder(builder: (_) {
              _loadReactions(m.id);
              final r = _reactions[m.id];
              return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final e in _emojis)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: GestureDetector(
                      onTap: () => _react(m, e),
                      child: AnimatedScale(
                        scale: r?.$2 == e ? 1.12 : 1,
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.elasticOut,
                        child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        decoration: BoxDecoration(
                          color: r?.$2 == e ? LoclColors.pink : LoclColors.pureWhite.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text((r?.$1[e] ?? 0) > 0 ? '$e ${r!.$1[e]}' : e,
                            style: const TextStyle(fontSize: 18, color: Color(0xFFFFFFFF), fontWeight: FontWeight.w800)),
                      ),
                      ),
                    ),
                  ),
              ]);
            }),
            const SizedBox(height: 10),
            LoclButton(
              label: 'Zum Spot', icon: Icons.place_outlined, expand: true, variant: LoclButtonVariant.dark,
              onPressed: () => LoclRoutes.spot(context, spot),
            ),
          ]),
        ),
      ]),
    );
  }
}
