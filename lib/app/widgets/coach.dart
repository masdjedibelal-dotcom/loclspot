import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_design.dart';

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
  const TourStep(this.target, this.title, this.text, this.icon, {this.slot, this.slots = 1, this.circle = false});
  final String target;
  final String title;
  final String text;
  final IconData icon;
  final int? slot;
  final int slots;
  final bool circle;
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
  static bool get off => Platform.environment.containsKey('FLUTTER_TEST');

  static const steps = [
    TourStep('post', 'Zeig, was los ist', 'Ein Foto von da, wo du gerade bist. Geht nur vor Ort und bleibt 24 Stunden.', Icons.photo_camera_rounded),
    TourStep('map', 'Alles auf der Karte', 'Hier siehst du auf einen Blick, wo gerade was los ist und wo deine Freunde sind.', Icons.map_rounded),
    TourStep('tabs', 'Entdecken', 'Top Spots, Events und „Plan mir den Tag“, wenn du nicht weißt, wohin.', Icons.explore_rounded, slot: 1, slots: 5),
    TourStep('tabs', 'Community', 'Gruppen mit Leuten, die das Gleiche mögen. Dort machst du bei Aktivitäten mit oder startest selbst eine.', Icons.groups_rounded, slot: 3, slots: 5),
  ];

  static Rect? _rectOf(TourStep s) {
    final box = _targets[s.target]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    var r = box.localToGlobal(Offset.zero) & box.size;
    if (s.slot != null) {
      final w = r.width / s.slots;
      r = Rect.fromLTWH(r.left + w * s.slot!, r.top, w, r.height);
    }
    return r;
  }

  /// Vom Home aufrufen, wenn es fertig geladen ist. Prüft selbst, ob die
  /// Tour schon lief und ob gerade nichts darüber liegt.
  static Future<void> maybeStart(BuildContext context, {required bool Function() ready}) async {
    if (off || _running) return;
    final p = await SharedPreferences.getInstance();
    _done = p.getBool('tour_done') ?? false;
    if (_done!) return;
    _running = true;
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
      if (ready() && ModalRoute.isCurrentOf(context) != false && steps.every(seen)) break;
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
    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => _TourOverlay(onDone: () {
          entry.remove();
          _running = false;
          endedAt = DateTime.now();
        }));
    overlay.insert(entry);
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({required this.onDone});
  final VoidCallback onDone;
  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> with TickerProviderStateMixin {
  int _i = 0;
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 420))..forward();
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  Rect _from = Rect.zero, _to = Rect.zero;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _to = _from = (Tour._rectOf(Tour.steps[0]) ?? Rect.zero).inflate(8);
    HapticFeedback.lightImpact();
  }

  @override
  void dispose() {
    _in.dispose();
    _move.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_closing) return;
    HapticFeedback.selectionClick();
    if (_i + 1 >= Tour.steps.length) return _close();
    final r = Tour._rectOf(Tour.steps[_i + 1]);
    if (r == null) return _close();
    setState(() {
      _from = Rect.lerp(_from, _to, Curves.easeInOutCubic.transform(_move.value))!;
      _to = r.inflate(8);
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
    final size = MediaQuery.sizeOf(context);
    final step = Tour.steps[_i];
    final last = _i == Tour.steps.length - 1;
    final fade = CurvedAnimation(parent: _in, curve: Curves.easeOut);
    return Material(
      type: MaterialType.transparency,
      child: FadeTransition(
        opacity: fade,
        child: AnimatedBuilder(
          animation: Listenable.merge([_move, _pulse]),
          builder: (context, _) {
            final hole = Rect.lerp(_from, _to, Curves.easeInOutCubic.transform(_move.value))!;
            final below = _to.center.dy < size.height * 0.5;
            const bw = 320.0;
            final left = (_to.center.dx - bw / 2).clamp(16.0, size.width - bw - 16);
            final arrowX = (_to.center.dx - left).clamp(26.0, bw - 26);
            return Stack(children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _next,
                  child: CustomPaint(painter: _HolePainter(hole: hole, circle: step.circle)),
                ),
              ),
              Positioned.fromRect(
                rect: hole.inflate(14),
                child: IgnorePointer(
                  child: CustomPaint(painter: _RingPainter(hole: hole, circle: step.circle, t: _pulse.value, offset: hole.inflate(14).topLeft)),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                left: left,
                width: bw,
                top: below ? _to.bottom + 14 : null,
                bottom: below ? null : size.height - _to.top + 14,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (below) Padding(padding: EdgeInsets.only(left: arrowX - 9), child: CustomPaint(size: const Size(18, 9), painter: _Arrow(up: true))),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (c, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a), child: c),
                    ),
                    child: _bubble(step, last, key: ValueKey(_i)),
                  ),
                  if (!below) Padding(padding: EdgeInsets.only(left: arrowX - 9), child: CustomPaint(size: const Size(18, 9), painter: _Arrow(up: false))),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _bubble(TourStep step, bool last, {Key? key}) => Container(
        key: key,
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
        decoration: BoxDecoration(
          color: LoclColors.card,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(gradient: LoclColors.gradient, borderRadius: BorderRadius.circular(12)),
              child: Icon(step.icon, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(step.title, style: LoclType.heading.copyWith(fontSize: 18, color: LoclColors.ink))),
          ]),
          const SizedBox(height: 8),
          Text(step.text, style: LoclType.text.copyWith(fontSize: 14.5, height: 1.4, color: LoclColors.grey)),
          const SizedBox(height: 12),
          Row(children: [
            // Fortschritt als Punkte.
            for (var k = 0; k < Tour.steps.length; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.only(right: 5),
                width: k == _i ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: k == _i ? LoclColors.pink : const Color(0xFFDDDDDD),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            const Spacer(),
            if (!last)
              TextButton(
                onPressed: _close,
                style: TextButton.styleFrom(foregroundColor: const Color(0xFF888888)),
                child: Text('Überspringen', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: _next,
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: LoclColors.gradient, borderRadius: BorderRadius.circular(999)),
                child: Text(last ? "Los geht's" : 'Weiter', style: LoclType.textStrong.copyWith(fontSize: 14, color: Colors.white)),
              ),
            ),
          ]),
        ]),
      );
}

class _HolePainter extends CustomPainter {
  _HolePainter({required this.hole, required this.circle});
  final Rect hole;
  final bool circle;
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Path()..addRect(Offset.zero & size);
    final h = Path();
    if (circle) {
      h.addOval(Rect.fromCircle(center: hole.center, radius: math.max(hole.width, hole.height) / 2));
    } else {
      h.addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(18)));
    }
    canvas.drawPath(Path.combine(PathOperation.difference, bg, h), Paint()..color = const Color(0xB3111111));
  }

  @override
  bool shouldRepaint(covariant _HolePainter old) => old.hole != hole;
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.hole, required this.circle, required this.t, required this.offset});
  final Rect hole;
  final bool circle;
  final double t;
  final Offset offset;
  @override
  void paint(Canvas canvas, Size size) {
    final r = hole.shift(-offset).inflate(2 + 12 * t);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = LoclColors.pink.withValues(alpha: (1 - t) * 0.9);
    if (circle) {
      canvas.drawCircle(r.center, math.max(r.width, r.height) / 2, p);
    } else {
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(18 + 6 * t)), p);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.t != t;
}

class _Arrow extends CustomPainter {
  _Arrow({required this.up});
  final bool up;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path();
    if (up) {
      p
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    } else {
      p
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    }
    canvas.drawPath(p..close(), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _Arrow old) => false;
}
