import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_design.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import 'common.dart' show StoreContext;

/// Einführungs-Tour (Belal 14.12.): genau einmal nach dem ersten Login,
/// 4 Schritte, alle auf dem Home-Bildschirm, nacheinander in einer Ebene.
/// Danach nie wieder, auch keine einzelnen Schritte. Startet erst, wenn das
/// Home fertig geladen ist und nichts darüber liegt.
///
/// Elemente melden sich mit [TourTarget] an. [slot]/[slots] teilt ein Element
/// in gleich breite Teile (z. B. die Tab-Leiste mit 5 Plätzen).
class TourTarget extends StatefulWidget {
  const TourTarget({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  final _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    Tour._targets[widget.id] = _key;
  }

  @override
  void dispose() {
    if (Tour._targets[widget.id] == _key) Tour._targets.remove(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _key, child: widget.child);
}

class TourStep {
  const TourStep(this.target, this.title, this.text, {required this.preview, this.slot, this.slots = 1, this.pill = false});
  final String target;

  /// Welche Mini-Vorschau die Karte zeigt (map, post, discover, community,
  /// none = nur Text, z. B. wenn der Ausschnitt schon alles zeigt).
  final String preview;
  final String title;
  final String text;
  final int? slot;
  final int slots;

  /// Ausschnitt als Pille (Umschalter, Tab) statt Rechteck mit runden Ecken.
  final bool pill;
}

class Tour {
  static final Map<String, GlobalKey> _targets = {};
  static bool _running = false;
  static bool? _done;

  /// Solange die Tour läuft oder noch kommen kann, warten andere Blätter
  /// (z. B. "Bist du gerade hier?").
  static bool get busy => !off && (_running || _done != true || _justEnded);

  /// Nach der Tour erst mal Ruhe: "Bist du gerade hier?" frühestens
  /// 3 Minuten später (Simulator-Test 14.12.: sonst zu viel in der ersten Minute).
  static DateTime? endedAt;
  static bool get _justEnded => endedAt != null && DateTime.now().difference(endedAt!) < const Duration(minutes: 3);
  static bool get off => !showInTests && Platform.environment.containsKey('FLUTTER_TEST');

  /// Nur für Screenshots der Tour (tool/shots).
  @visibleForTesting
  static bool showInTests = false;

  /// Volle App: Karte, Posten, Entdecken, Community.
  static const steps = [
    TourStep('map', 'Finde, was um dich los ist', 'Auf der Karte siehst du, wo gerade was los ist und was offen hat.', preview: 'map', pill: true),
    TourStep('post', 'Zeig, was los ist', 'Ein Foto von da, wo du gerade bist. Geht nur vor Ort und bleibt 24 Stunden.', preview: 'post'),
    _discover,
    _community,
  ];

  /// Leere App (Ruhig-Modus, Belal 15.12.): "Plan mir den Tag" direkt im
  /// Home zuerst, dann Posten als "Sei der Erste", Karte ohne Freunde,
  /// Community mit den dale-Gruppen. Keine Versprechen, die es noch nicht gibt.
  static const quietSteps = [
    TourStep('plan', 'Plan mir den Tag', 'Keine Idee? Sag, worauf du Lust hast, und dale plant dir den Tag.', preview: 'none'),
    TourStep('post', 'Sei der Erste hier', 'Zeig mit einem Foto, wo du gerade bist. Geht nur vor Ort und bleibt 24 Stunden.', preview: 'post'),
    TourStep('map', 'Offen und gut', 'Auf der Karte siehst du, was gerade offen hat und sich lohnt.', preview: 'none', pill: true),
    _quietCommunity,
  ];

  /// Ruhig, aber "Plan mir den Tag" passt nicht auf den ersten Bildschirm
  /// (kleine iPhones, große Schrift): Entdecken-Tab statt Streifen.
  static const quietStepsSmall = [
    TourStep('post', 'Sei der Erste hier', 'Zeig mit einem Foto, wo du gerade bist. Geht nur vor Ort und bleibt 24 Stunden.', preview: 'post'),
    TourStep('map', 'Offen und gut', 'Auf der Karte siehst du, was gerade offen hat und sich lohnt.', preview: 'none', pill: true),
    _discover,
    _quietCommunity,
  ];

  static const _discover = TourStep('tabs', 'Entdecken', 'Top Spots, Events und „Plan mir den Tag“, wenn du nicht weißt, wohin.', preview: 'discover', slot: 1, slots: 5);
  static const _community = TourStep('tabs', 'Community', 'Gruppen mit Leuten, die das Gleiche mögen. Dort machst du bei Aktivitäten mit oder startest selbst eine, und dann trefft ihr euch draußen.', preview: 'community', slot: 3, slots: 5);
  static const _quietCommunity = TourStep('tabs', 'Community', 'Gruppen von dale zu dem, was du magst. Starte dort eine Aktivität, und andere machen mit.', preview: 'community', slot: 3, slots: 5);

  static Rect? _rectOf(TourStep s) {
    final box = _targets[s.target]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    var r = box.localToGlobal(Offset.zero) & box.size;
    if (s.slot != null) {
      // Die Tab-Leiste hat innen 6 pt Rand links und rechts (LoclTabBar).
      const inset = 6.0;
      final w = (r.width - 2 * inset) / s.slots;
      r = Rect.fromLTWH(r.left + inset + w * s.slot!, r.top, w, r.height);
    }
    return r;
  }

  /// Vom Home aufrufen, wenn es fertig geladen ist. Prüft selbst, ob die
  /// Tour schon lief und ob gerade nichts darüber liegt.
  /// [quiet]: Home ist gerade im Ruhig-Modus (leere App), dann die
  /// passende Fassung ([quietSteps]).
  static Future<void> maybeStart(BuildContext context, {required bool Function() ready, bool Function()? quiet}) async {
    if (off || _running) return;
    final p = await SharedPreferences.getInstance();
    _done = p.getBool('tour_done') ?? false;
    if (_done!) return;
    _running = true;
    var chosen = steps;
    // Warten, bis alles steht (Ladebildschirm weg, Übergänge fertig).
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!context.mounted) {
        _running = false;
        return;
      }
      final h = MediaQuery.sizeOf(context).height;
      bool seen(TourStep s) {
        final r = _rectOf(s);
        return r != null && r.top >= 0 && r.bottom <= h;
      }
      final options = quiet?.call() == true ? [quietSteps, quietStepsSmall] : [steps];
      final fits = options.where((o) => o.every(seen)).firstOrNull;
      if (fits != null && ready() && ModalRoute.isCurrentOf(context) != false) {
        chosen = fits;
        break;
      }
      if (i == 39) {
        _running = false;
        _done = true; // diesmal nicht geklappt, andere Blätter nicht blockieren
        return;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!context.mounted || !ready() || ModalRoute.isCurrentOf(context) == false) {
      _running = false;
      return;
    }
    // Ab jetzt gilt sie als gesehen, auch wenn die App mittendrin schließt.
    await p.setBool('tour_done', true);
    _done = true;
    if (!context.mounted) return;
    final store = context.store;
    // Fotos der Vorzeige-Orte für die Mini-Vorschauen (höchstens 4, je Ort
    // einmal pro Sitzung, meist schon da).
    try {
      await store.ensureCovers(store.showcaseSpots()).timeout(const Duration(seconds: 3));
    } catch (_) {}
    if (!context.mounted) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => _TourOverlay(store: store, steps: chosen, onDone: () {
          entry.remove();
          _running = false;
          endedAt = DateTime.now();
        }));
    overlay.insert(entry);
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({required this.store, required this.steps, required this.onDone});
  final LoclStore store;
  final List<TourStep> steps;
  final VoidCallback onDone;
  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

/// Belal 14.12. (Variante A): Rest dunkel, nur ein sauberer Ausschnitt mit
/// feiner Kante, der immer im Bildschirm bleibt. Kein pulsierender Ring, kein
/// Farbverlauf, keine Symbol-Kachel: die Karte zeigt eine echte Mini-Vorschau
/// aus der App (dein Moment, Karte mit Freunden, Top Spots, Gruppe).
class _TourOverlayState extends State<_TourOverlay> with TickerProviderStateMixin {
  int _i = 0;
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 380))..forward();
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 460), value: 1);
  Rect _from = Rect.zero, _to = Rect.zero;
  double _fromR = 20, _toR = 20;
  bool _closing = false;
  late final List<Widget?> _previews = [
    for (final s in widget.steps)
      switch (s.preview) {
        'map' => _mapPreview(widget.store),
        'post' => _postPreview(widget.store),
        'discover' => _discoverPreview(widget.store),
        'community' => _communityPreview(widget.store),
        _ => null,
      },
  ];
  List<TourStep> get _steps => widget.steps;

  @override
  void initState() {
    super.initState();
    HapticFeedback.lightImpact();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_to == Rect.zero) {
      _to = _from = _holeFor(_steps[0]) ?? Rect.zero;
      _toR = _fromR = _radiusFor(_steps[0], _to);
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _move.dispose();
    super.dispose();
  }

  /// Ausschnitt um das Element, aber nie über den Bildschirmrand hinaus.
  Rect? _holeFor(TourStep s) {
    final r = Tour._rectOf(s);
    if (r == null) return null;
    final size = MediaQuery.sizeOf(context);
    // Tab (Belal 14.12.): Ausschnitt genau so hoch wie die Leiste, sonst
    // schaute oben und unten der Inhalt hinter der Leiste hervor.
    final g = s.slot != null ? Rect.fromLTRB(r.left - 2, r.top, r.right + 2, r.bottom) : r.inflate(s.pill ? 4 : 6);
    const m = 6.0;
    return Rect.fromLTRB(math.max(g.left, m), math.max(g.top, m), math.min(g.right, size.width - m), math.min(g.bottom, size.height - m));
  }

  double _radiusFor(TourStep s, Rect r) => s.pill || s.slot != null ? r.shortestSide / 2 : math.min(22, r.shortestSide / 2);

  double get _t => Curves.easeInOutCubic.transform(_move.value);

  Future<void> _next() async {
    if (_closing) return;
    HapticFeedback.selectionClick();
    if (_i + 1 >= _steps.length) return _close();
    final step = _steps[_i + 1];
    final r = _holeFor(step);
    if (r == null) return _close();
    setState(() {
      _from = Rect.lerp(_from, _to, _t)!;
      _fromR = _fromR + (_toR - _fromR) * _t;
      _to = r;
      _toR = _radiusFor(step, r);
      _i++;
    });
    _move.forward(from: 0);
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    await _in.reverse();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final size = mq.size;
    final step = _steps[_i];
    final last = _i == _steps.length - 1;
    final below = _to.center.dy < size.height * 0.5;
    // Wenig Platz (kleine iPhones): Vorschau weglassen statt abschneiden.
    final room = below ? size.height - mq.padding.bottom - _to.bottom - 14 : _to.top - mq.padding.top - 14;
    final preview = room >= 300 ? _previews[_i] : null;
    return Material(
      type: MaterialType.transparency,
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _in, curve: Curves.easeOut),
        child: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _next,
              child: AnimatedBuilder(
                animation: _move,
                builder: (context, _) {
                  final hole = Rect.lerp(_from, _to, _t)!;
                  final radius = _fromR + (_toR - _fromR) * _t;
                  // Belal 14.12.: tiefes, leicht warmes Schwarz mit etwas
                  // Unschärfe, keine Farbe. Nur außerhalb des Ausschnitts.
                  return ClipPath(
                    clipper: _OutsideClip(hole: hole, radius: radius),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                      child: CustomPaint(size: Size.infinite, painter: _SpotlightPainter(hole: hole, radius: radius)),
                    ),
                  );
                },
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            left: 14,
            right: 14,
            top: below ? _to.bottom + 14 : null,
            bottom: below ? null : size.height - _to.top + 14,
            child: _card(step, last, preview),
          ),
        ]),
      ),
    );
  }

  Widget _card(TourStep step, bool last, Widget? preview) => Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 8),
        decoration: BoxDecoration(
          color: LoclColors.card,
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 30, offset: Offset(0, 10))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
              layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, if (current != null) current]),
              child: Column(
                key: ValueKey(_i),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (preview != null) ...[preview, const SizedBox(height: 14)],
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(step.title, style: LoclType.heading.copyWith(fontSize: 20, color: LoclColors.ink)),
                      const SizedBox(height: 4),
                      Text(step.text, style: LoclType.text.copyWith(fontSize: 14.5, height: 1.42, color: LoclColors.grey)),
                    ]),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            const SizedBox(width: 4),
            for (var k = 0; k < _steps.length; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.only(right: 5),
                width: k == _i ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: k == _i ? LoclColors.ink : LoclColors.grey.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            const Spacer(),
            if (!last)
              TextButton(
                onPressed: _close,
                style: TextButton.styleFrom(foregroundColor: LoclColors.grey, minimumSize: const Size(44, 44)),
                child: Text('Überspringen', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: LoclColors.grey)),
              ),
            const SizedBox(width: 4),
            Semantics(
              button: true,
              child: Pressable(
                onTap: _next,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(22)),
                  child: Text(last ? "Los geht's" : 'Weiter', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.pureWhite)),
                ),
              ),
            ),
          ]),
        ]),
      );
}

// ------------------------------------------------------------ Vorschauen
// Echte Inhalte aus der App statt Symbolen. Fehlen Daten, gibt es keine
// Vorschau, nur den Text.

Widget _box({required Widget child, EdgeInsets padding = const EdgeInsets.all(10)}) => Container(
      padding: padding,
      decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(16)),
      child: child,
    );

Widget _photo(String url, {double? width, double? height, double radius = 12, Color? ring}) => Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(ring == null ? 0 : 2),
      decoration: BoxDecoration(color: ring, borderRadius: BorderRadius.circular(radius)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ring == null ? radius : radius - 2),
        child: NetImage(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => ColoredBox(color: LoclColors.line)),
      ),
    );

Widget _face(LoclPerson p, double size, {Color? ring}) => Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: ring ?? LoclColors.lilac, shape: BoxShape.circle),
      child: ClipOval(
        child: p.avatarUrl == null
            ? ColoredBox(
                color: LoclColors.cream,
                child: Center(child: Text(p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase(), style: LoclType.meta.copyWith(fontWeight: FontWeight.w800, color: LoclColors.ink))),
              )
            : NetImage(p.avatarUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => ColoredBox(color: LoclColors.cream)),
      ),
    );

String? _momentPhoto(LoclStore store, LoclMoment m) {
  if (!m.isVideo && m.mediaUrl != null) return m.mediaUrl;
  final sp = store.spot(m.spotId);
  return sp == null ? null : store.coverFor(sp);
}

String? _spotPhoto(LoclStore store, LoclSpot s) => store.coverFor(s);

Widget? _postPreview(LoclStore store) {
  String? img;
  String? place;
  // Belal 15.12.: Beispiel-Moment an einem der besten Orte Münchens, nicht
  // am nächstbesten kleinen Ort um die Ecke.
  final top = store.showcaseSpots().where((s) => _spotPhoto(store, s) != null).firstOrNull;
  if (top != null) {
    img = _spotPhoto(store, top);
    place = top.name;
  }
  for (final m in top != null ? const <LoclMoment>[] : store.moments) {
    img = _momentPhoto(store, m);
    if (img != null) {
      place = store.spot(m.spotId)?.name;
      break;
    }
  }
  final near = top != null ? null : store.namedNearby.where((s) => _spotPhoto(store, s) != null).firstOrNull;
  img ??= near == null ? null : _spotPhoto(store, near);
  place = near?.name ?? place;
  if (img == null || place == null) return null;
  final until = DateTime.now().add(const Duration(hours: 24));
  final hh = until.hour.toString().padLeft(2, '0'), mm = until.minute.toString().padLeft(2, '0');
  return _box(
    child: Row(children: [
      _photo(img, width: 54, height: 74, ring: LoclColors.hotPink),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Du · gerade eben', style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.grey)),
          const SizedBox(height: 1),
          Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14.5, color: LoclColors.ink)),
          const SizedBox(height: 3),
          Text('sichtbar bis morgen $hh:$mm', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.hotPink)),
        ]),
      ),
    ]),
  );
}

Widget? _mapPreview(LoclStore store) {
  final photos = <String>[];
  for (final m in store.moments) {
    final p = _momentPhoto(store, m);
    if (p != null && !photos.contains(p)) photos.add(p);
    if (photos.length == 2) break;
  }
  final friend = store.friendLocations.map((f) => f.person).firstOrNull ??
      store.moments.map((m) => m.author).where((p) => p.id != store.userId && p.avatarUrl != null).firstOrNull;
  final n = store.meetups.length;
  if (photos.isEmpty && friend == null) return null;
  return ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: SizedBox(
      height: 92,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _MiniStreets(bg: LoclColors.cream, line: LoclColors.line))),
        if (photos.isNotEmpty) Positioned(left: 36, top: 14, child: _photo(photos[0], width: 40, height: 40, radius: 12, ring: LoclColors.hotPink)),
        if (photos.length > 1) Positioned(left: 118, top: 44, child: _photo(photos[1], width: 32, height: 32, radius: 10, ring: LoclColors.hotPink)),
        if (friend != null)
          Positioned(
            left: 176,
            top: 36,
            child: Row(children: [
              _face(friend, 32, ring: LoclColors.mint),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: LoclColors.card, borderRadius: BorderRadius.circular(10)),
                child: Text(friend.name.split(' ').first, style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: LoclColors.ink)),
              ),
            ]),
          ),
        if (n > 0)
          Positioned(
            right: 10,
            top: 10,
            child: Container(
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: LoclColors.activity, borderRadius: BorderRadius.circular(13)),
              child: Text(n == 1 ? '1 Aktivität' : '$n Aktivitäten', style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: LoclColors.pureWhite)),
            ),
          ),
      ]),
    ),
  );
}

Widget? _discoverPreview(LoclStore store) {
  final spots = <LoclSpot>[];
  // Belal 15.12.: Top Spots zeigen, also die besten Orte Münchens zuerst.
  for (final s in [...store.showcaseSpots(), ...store.forYou, ...store.namedNearby]) {
    if (s.hasName && _spotPhoto(store, s) != null && !spots.any((x) => x.id == s.id)) spots.add(s);
    if (spots.length == 2) break;
  }
  if (spots.isEmpty) return null;
  Widget tile(LoclSpot s) => Expanded(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: 58, child: NetImage(_spotPhoto(store, s)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => ColoredBox(color: LoclColors.line))),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 12, color: LoclColors.ink)),
                Text(s.categoryLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 11, color: LoclColors.grey)),
              ]),
            ),
          ]),
        ),
      );
  return Row(children: [
    tile(spots[0]),
    const SizedBox(width: 8),
    if (spots.length > 1) tile(spots[1]) else const Spacer(),
  ]);
}

Widget? _communityPreview(LoclStore store) {
  final g = store.publicGroups.firstOrNull;
  if (g == null) return null;
  final faces = <LoclPerson>[];
  for (final m in store.moments) {
    if (m.author.avatarUrl != null && !faces.any((p) => p.id == m.author.id)) faces.add(m.author);
    if (faces.length == 3) break;
  }
  return _box(
    padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
    child: Row(children: [
      if (g.coverUrl != null)
        _photo(g.coverUrl!, width: 44, height: 44, radius: 12)
      else if (faces.isNotEmpty)
        SizedBox(
          width: 34.0 + (faces.length - 1) * 22,
          height: 34,
          child: Stack(children: [
            for (var k = 0; k < faces.length; k++) Positioned(left: k * 22.0, child: _face(faces[k], 34)),
          ]),
        ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14.5, color: LoclColors.ink)),
          if (g.memberCount > 0)
            Text(g.memberCount == 1 ? '1 Mitglied' : '${g.memberCount} Mitglieder', style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.grey)),
        ]),
      ),
    ]),
  );
}

/// Angedeutete Straßen für die Mini-Karte (ruhig, ohne Google-Karte).
class _MiniStreets extends CustomPainter {
  _MiniStreets({required this.bg, required this.line});
  final Color bg, line;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final p = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final w = size.width, h = size.height;
    canvas.drawLine(Offset(0, h * 0.62), Offset(w, h * 0.38), p);
    canvas.drawLine(Offset(w * 0.22, 0), Offset(w * 0.34, h), p);
    canvas.drawLine(Offset(w * 0.62, 0), Offset(w * 0.55, h), p);
    canvas.drawLine(Offset(0, h * 0.18), Offset(w * 0.5, h * 0.26), p..strokeWidth = 1.2);
    canvas.drawLine(Offset(w * 0.45, h * 0.85), Offset(w, h * 0.9), p);
    canvas.drawLine(Offset(w * 0.8, 0), Offset(w * 0.86, h), p);
  }

  @override
  bool shouldRepaint(covariant _MiniStreets old) => old.bg != bg || old.line != line;
}

class _OutsideClip extends CustomClipper<Path> {
  _OutsideClip({required this.hole, required this.radius});
  final Rect hole;
  final double radius;
  @override
  Path getClip(Size size) => Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(RRect.fromRectAndRadius(hole, Radius.circular(radius))),
      );

  @override
  bool shouldReclip(covariant _OutsideClip old) => old.hole != hole || old.radius != radius;
}

/// Alles dunkel, nur der Ausschnitt bleibt frei, mit feiner heller Kante.
class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter({required this.hole, required this.radius});
  final Rect hole;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(hole, Radius.circular(radius));
    final bg = Path()..addRect(Offset.zero & size);
    canvas.drawPath(Path.combine(PathOperation.difference, bg, Path()..addRRect(rr)), Paint()..color = const Color(0xBF0E0B0C));
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x40FFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter old) => old.hole != hole || old.radius != radius;
}
