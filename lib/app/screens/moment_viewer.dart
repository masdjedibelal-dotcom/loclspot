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
import 'list_screen.dart' show SlowZoom;

/// Vollbild-Ansicht der Momente (Belal 14.12.): wie das Magazin der Listen
/// waagerecht zum Durchwischen, jedes Bild mit Parallaxe und langsamem Zoom,
/// Nummer und Spot groß, oben Fortschrittspunkte. Tippen = weiter,
/// nach unten ziehen = zu. Das Bild fliegt aus der Kachel im Home herein
/// (Hero 'moment_<spotId>') und beim Schließen dorthin zurück.
String momentHeroTag(String spotId) => 'moment_$spotId';

class MomentViewer extends StatefulWidget {
  const MomentViewer({super.key, required this.spotIds, this.start = 0, this.authorId});
  final List<String> spotIds;
  final int start;

  /// Nur die Momente dieser Person, älteste zuerst (wie "Deine Story").
  final String? authorId;

  @override
  State<MomentViewer> createState() => _MomentViewerState();
}

class _MomentViewerState extends State<MomentViewer> {
  late int _spot = widget.start.clamp(0, widget.spotIds.length - 1);

  /// Alle Momente aller Spots in einer Reihe (Spot-Id, Moment).
  List<(String, LoclMoment)> _items = [];
  int _k = 0;
  PageController? _pages;
  // Nach unten ziehen zum Schließen.
  double _drag = 0;
  VideoPlayerController? _video;
  final Map<String, (Map<String, int>, String?)> _reactions = {};
  final Set<String> _asked = {};

  // Belal 14.12.: statt sechs Emojis eine Leiste wie bei Insta: Antworten,
  // ein Herz, "Ich komm vorbei". Zahlen sieht niemand, nur die Person bekommt
  // Bescheid.
  static const _heart = '❤️';
  final _reply = TextEditingController();
  // Belal 14.12.: Beim Schreiben wächst das Feld über die ganze Breite,
  // "Ich komm vorbei" und Herz blenden aus (wie bei Instagram).
  late final _replyFocus = FocusNode()..addListener(_onReplyFocus);
  bool _typing = false;
  void _onReplyFocus() {
    if (mounted && _typing != _replyFocus.hasFocus) setState(() => _typing = _replyFocus.hasFocus);
  }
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

  LoclMoment? get _cur => _items.isEmpty ? null : _items[_k.clamp(0, _items.length - 1)].$2;

  bool _prefetched = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pages == null) {
      final store = context.store;
      if (widget.authorId != null) {
        // Belal 14.12.: eigene Momente der Reihe nach, wie bei Insta.
        final mine = [for (final m in store.moments) if (m.author.id == widget.authorId) m]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        _items.addAll([for (final m in mine) (m.spotId, m)]);
      } else {
        for (final (si, id) in widget.spotIds.indexed) {
          if (si == _spot) _k = _items.length;
          for (final m in store.momentsBySpot[id] ?? const <LoclMoment>[]) {
            _items.add((id, m));
          }
        }
      }
      _pages = PageController(initialPage: _k);
    }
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
    final upcoming = [for (final it in _items.skip(_k).take(4)) it.$2];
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
    _replyFocus.dispose();
    _video?.dispose();
    _pages?.dispose();
    super.dispose();
  }

  void _prepareVideo() {
    final m = _cur;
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
    if (_k + 1 >= _items.length) {
      Navigator.of(context).maybePop();
      return;
    }
    _pages?.nextPage(duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
  }

  void _onPage(int k) {
    setState(() {
      _k = k;
      _spot = widget.spotIds.indexOf(_items[k].$1);
      _reply.clear();
    });
    _prepareVideo();
    _precacheAhead();
  }

  Future<void> _menu(BuildContext anchor, LoclMoment m) async {
    final store = context.store;
    final choice = await showGlassMenu<String>(anchor, [
      if (m.credit != null) GlassMenuItem('credit', Icons.info_outline_rounded, 'Bildnachweis', subtitle: m.credit),
      const GlassMenuItem('report', Icons.flag_outlined, 'Moment melden', destructive: true),
      GlassMenuItem('block', Icons.block_rounded, '${m.author.firstName} blockieren', destructive: true),
    ]);
    if (choice == 'credit') return;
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
    if (_items.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFF111111),
        body: Center(
            child: TextButton(onPressed: () => Navigator.pop(context), child: Text('Keine Momente mehr', style: TextStyle(color: LoclColors.pureWhite)))),
      );
    }
    final (spotId, m) = _items[_k.clamp(0, _items.length - 1)];
    final spot = store.spot(spotId);
    if (spot == null) {
      return Scaffold(
          backgroundColor: const Color(0xFF111111), body: Center(child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Zurück'))));
    }
    if (!spot.hasName) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureInfo([spot]));
    final top = MediaQuery.paddingOf(context).top;
    final n = _items.length;

    final fade = (1 - _drag / 400).clamp(0.0, 1.0);
    return GestureDetector(
      onVerticalDragUpdate: (d) => setState(() => _drag = (_drag + d.delta.dy).clamp(0, 2000)),
      onVerticalDragEnd: (d) {
        if (_drag > 110 || (d.primaryVelocity ?? 0) > 800) {
          Navigator.of(context).maybePop();
        } else {
          setState(() => _drag = 0);
        }
      },
      child: Scaffold(
        backgroundColor: Color.fromRGBO(17, 17, 17, fade),
        body: Transform.translate(
          offset: Offset(0, _drag),
          child: Transform.scale(
            scale: 1 - (_drag / 1600).clamp(0.0, 0.3),
            child: Stack(fit: StackFit.expand, children: [
              PageView.builder(
                controller: _pages,
                itemCount: n,
                onPageChanged: _onPage,
                itemBuilder: (_, i) {
                  final it = _items[i].$2;
                  final sp = store.spot(_items[i].$1);
                  final photo = it.mediaUrl != null && !it.isVideo;
                  return AnimatedBuilder(
                    animation: _pages!,
                    builder: (_, __) {
                      final page = _pages!.hasClients && _pages!.position.haveDimensions ? (_pages!.page ?? _k.toDouble()) : _k.toDouble();
                      final o = (page - i).clamp(-1.0, 1.0);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _next,
                        onDoubleTap: () => _reactions[it.id]?.$2 == _heart ? _burst(_heart) : _react(it, _heart),
                        child: ClipRect(
                          child: Stack(fit: StackFit.expand, children: [
                            _hero(
                              i,
                              Stack(fit: StackFit.expand, children: [
                                Container(color: it.mediaUrl != null ? const Color(0xFF1B1B1F) : (sp?.mood.color ?? const Color(0xFF1B1B1F))),
                                // Bild zoomt sanft. Keine Parallaxe mehr (Belal 14.12., Build 72):
                                // das Verschieben im Bild ließ beim Reinwischen einen dunklen Rand
                                // sehen, weil der Zoom das Bild nicht weit genug vergrößert.
                                SlowZoom(
                                  active: i == _k,
                                  child: photo
                                      ? Image.network(it.mediaUrl!, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox())
                                      : (it.isVideo && i == _k && _video?.value.isInitialized == true)
                                          ? FittedBox(
                                              fit: BoxFit.cover,
                                              child: SizedBox(width: _video!.value.size.width, height: _video!.value.size.height, child: VideoPlayer(_video!)))
                                          : const SizedBox(),
                                ),
                                // Die Seite, die geht, dunkelt leicht ab: wirkt wie ein Stapel.
                                IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: (o.abs() * 0.45).clamp(0.0, 0.45)))),
                              ]),
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Color(0x99000000), Color(0x00000000), Color(0x22000000), Color(0xE6000000)],
                                  stops: [0, 0.22, 0.5, 1],
                                ),
                              ),
                            ),
                          ]),
                        ),
                      );
                    },
                  );
                },
              ),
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
                                scale: 0.6 + 1.4 * Curves.elasticOut.transform(t.clamp(0, 1)),
                                child: Icon(Icons.favorite_rounded, size: 84, color: LoclColors.pink)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // Oben: Fortschritt als Punkte (aktueller als langer Strich).
              Positioned(
                left: 0,
                right: 0,
                top: top + 6,
                child: IgnorePointer(
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var k = (_k - 6).clamp(0, n); k < n && k < (_k - 6).clamp(0, n) + 14; k++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: k == _k ? 22 : 6,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: k == _k ? 1 : 0.45),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ]),
                ),
              ),
              // Wer und wann, Menü, Schließen.
              Positioned(
                left: 14,
                right: 6,
                top: top + 16,
                child: Row(children: [
                  Expanded(
                    child: _pageFade(Row(children: [
                      GestureDetector(onTap: () => LoclRoutes.person(context, m.author), child: personAvatarOf(m.author, size: 38)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => LoclRoutes.person(context, m.author),
                          child: Row(children: [
                            Flexible(
                                child: Text(m.author.firstName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: LoclType.textStrong.copyWith(color: LoclColors.pureWhite, fontSize: 15))),
                            const SizedBox(width: 6),
                            Text(m.agoText(store.now), style: LoclType.meta.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.8), fontSize: 13)),
                          ]),
                        ),
                      ),
                    ])),
                  ),
                  Builder(
                      builder: (b) =>
                          IconButton(tooltip: 'Mehr', onPressed: () => _menu(b, m), icon: Icon(Icons.more_horiz_rounded, color: LoclColors.pureWhite))),
                  IconButton(
                      tooltip: 'Schließen', onPressed: () => Navigator.of(context).maybePop(), icon: Icon(Icons.close_rounded, color: LoclColors.pureWhite)),
                ]),
              ),
              // Text direkt aufs Bild, darunter der Ort zum Hingehen.
              Positioned(
                left: 16,
                right: 16,
                bottom: MediaQuery.paddingOf(context).bottom + 12,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Wie im Magazin: Nummer, Spot groß.
                  _pageFade(Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${(_k + 1).toString().padLeft(2, '0')} / ${n.toString().padLeft(2, '0')}',
                          style: LoclType.title.copyWith(fontSize: 15, color: LoclColors.hotPink, letterSpacing: 1.2)),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () => LoclRoutes.spot(context, spot),
                        child: Text(spot.hasName ? spot.name : 'Spot',
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.hero.copyWith(fontSize: 36, color: Colors.white, height: 1.0)),
                      ),
                      const SizedBox(height: 10),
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
                              ['Zum Spot', if (spot.distanceKm != null) reachText(spot.distanceKm)].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: LoclType.textStrong
                                  .copyWith(color: LoclColors.pureWhite, fontSize: 14, shadows: const [Shadow(color: Color(0x99000000), blurRadius: 6)]),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, size: 18, color: LoclColors.pureWhite),
                        ]),
                      ),
                    ],
                  )),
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
                              focusNode: _replyFocus,
                              style: LoclType.text.copyWith(color: LoclColors.pureWhite, fontSize: 15),
                              cursorColor: LoclColors.pureWhite,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendReply(m, spot.hasName ? spot.name : 'dir'),
                              decoration: InputDecoration(
                                hintText: 'Antworten an ${m.author.firstName} …',
                                hintStyle: LoclType.text.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.75), fontSize: 15),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                                // Beim Schreiben: Senden-Pfeil im Feld.
                                suffixIcon: _typing
                                    ? ValueListenableBuilder<TextEditingValue>(
                                        valueListenable: _reply,
                                        builder: (_, v, __) => IconButton(
                                          tooltip: 'Senden',
                                          onPressed: v.text.trim().isEmpty ? null : () => _sendReply(m, spot.hasName ? spot.name : 'dir'),
                                          icon: Icon(Icons.arrow_upward_rounded,
                                              color: v.text.trim().isEmpty ? const Color(0x66FFFFFF) : LoclColors.pureWhite),
                                        ),
                                      )
                                    : null,
                                filled: true,
                                fillColor: const Color(0x22FFFFFF),
                                enabledBorder:
                                    OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: Color(0x99FFFFFF))),
                                focusedBorder:
                                    OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: const BorderSide(color: Color(0xFFFFFFFF))),
                              ),
                            ),
                          ),
                        ),
                        // Reihenfolge (Belal 14.12.): Feld, "Ich komm vorbei", Herz rechts.
                        // Beim Schreiben klappen beide weg, das Feld nimmt die Breite.
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 160),
                            child: _typing
                                ? const SizedBox(key: ValueKey('typing'), height: 44)
                                : Row(key: const ValueKey('actions'), mainAxisSize: MainAxisSize.min, children: [
                                    const SizedBox(width: 8),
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
                                    const SizedBox(width: 2),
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
                                          child: Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                              size: 30, color: liked ? LoclColors.pink : LoclColors.pureWhite),
                                        ),
                                      ),
                                    ),
                                  ]),
                          ),
                        ),
                      ]);
                    }),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Texte über dem Bild gibt es nur einmal (Belal 14.12., Build 72: beim
  /// Wischen lagen Titel und Spot zweier Seiten übereinander). Sie folgen dem
  /// Wischen: blenden aus, sobald die Seite sich bewegt, wechseln den Inhalt
  /// in der Mitte (dann unsichtbar) und kommen von der anderen Seite wieder.
  Widget _pageFade(Widget child) => AnimatedBuilder(
        animation: _pages!,
        child: child,
        builder: (_, c) {
          final p = _pages!.hasClients && _pages!.position.haveDimensions ? (_pages!.page ?? _k.toDouble()) : _k.toDouble();
          final d = p - _k;
          final t = (1 - d.abs() / 0.35).clamp(0.0, 1.0);
          return IgnorePointer(
            ignoring: t < 0.6,
            child: Opacity(
              opacity: Curves.easeOut.transform(t),
              child: Transform.translate(offset: Offset(-d * 48, 0), child: c),
            ),
          );
        },
      );

  /// Nur die gerade sichtbare Seite trägt das Hero-Tag (sonst doppelt).
  Widget _hero(int i, Widget child) => i == _k ? Hero(tag: momentHeroTag(_items[i].$1), child: child) : child;
}
