import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_design.dart';

/// Tipps beim ersten Mal (Belal 14.12.): nur für die wichtigen Funktionen,
/// je Tipp genau einmal. Der Bildschirm wird abgedunkelt, das Element bekommt
/// einen Lichtkegel mit pulsierendem Ring, daneben eine Sprechblase mit Titel,
/// kurzem Satz und "Verstanden". Immer nur ein Tipp gleichzeitig; liegen auf
/// einer Seite mehrere, kommen sie nacheinander (nach [order]).
class CoachMark extends StatefulWidget {
  const CoachMark({
    super.key,
    required this.id,
    required this.title,
    required this.text,
    required this.child,
    this.icon,
    this.order = 0,
    this.circle = false,
  });

  /// Eindeutig, wird gemerkt ("coach_<id>").
  final String id;
  final String title;
  final String text;
  final IconData? icon;
  final Widget child;

  /// Kleinere Zahl kommt zuerst.
  final int order;

  /// Lichtkegel rund statt abgerundetes Rechteck.
  final bool circle;

  @override
  State<CoachMark> createState() => _CoachMarkState();
}

class _Coach {
  static bool _active = false;
  static final Set<String> _done = {};
  static SharedPreferences? _prefs;
  static final ValueNotifier<int> _tick = ValueNotifier(0);
  static bool get off => Platform.environment.containsKey('FLUTTER_TEST');
}

class _CoachMarkState extends State<CoachMark> {
  final _key = GlobalKey();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (_Coach.off) return;
    _Coach._tick.addListener(_schedule);
    _schedule();
  }

  @override
  void dispose() {
    _t?.cancel();
    _Coach._tick.removeListener(_schedule);
    super.dispose();
  }

  void _schedule() {
    _t?.cancel();
    // Kurz warten, bis die Seite steht und Übergänge fertig sind; kleinere
    // order zuerst.
    _t = Timer(Duration(milliseconds: 900 + widget.order * 150), _try);
  }

  Future<void> _try() async {
    if (!mounted || _Coach._active || _Coach._done.contains(widget.id)) return;
    final p = _Coach._prefs ??= await SharedPreferences.getInstance();
    if (p.getBool('coach_${widget.id}') ?? false) {
      _Coach._done.add(widget.id);
      return;
    }
    if (!mounted || _Coach._active) return;
    // Nur auf der obersten Seite und wenn kein Blatt offen ist.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (!TickerMode.valuesOf(context).enabled) return;
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final screen = MediaQuery.sizeOf(context);
    if (rect.bottom < 0 || rect.top > screen.height || rect.width == 0) return;
    _Coach._active = true;
    _Coach._done.add(widget.id);
    await p.setBool('coach_${widget.id}', true);
    if (!mounted) {
      _Coach._active = false;
      return;
    }
    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _CoachOverlay(
        rect: rect,
        circle: widget.circle,
        title: widget.title,
        text: widget.text,
        icon: widget.icon,
        onDone: () {
          entry.remove();
          _Coach._active = false;
          // Nächster Tipp auf dieser Seite darf kommen.
          _Coach._tick.value++;
        },
      ),
    );
    overlay.insert(entry);
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _key, child: widget.child);
}

class _CoachOverlay extends StatefulWidget {
  const _CoachOverlay({required this.rect, required this.circle, required this.title, required this.text, required this.onDone, this.icon});
  final Rect rect;
  final bool circle;
  final String title;
  final String text;
  final IconData? icon;
  final VoidCallback onDone;

  @override
  State<_CoachOverlay> createState() => _CoachOverlayState();
}

class _CoachOverlayState extends State<_CoachOverlay> with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))..forward();
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    HapticFeedback.lightImpact();
  }

  @override
  void dispose() {
    _in.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    HapticFeedback.selectionClick();
    await _in.reverse();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final hole = widget.rect.inflate(8);
    final below = hole.center.dy < size.height * 0.55;
    const bw = 300.0;
    final left = (hole.center.dx - bw / 2).clamp(16.0, size.width - bw - 16);
    final arrowX = (hole.center.dx - left).clamp(24.0, bw - 24);
    final fade = CurvedAnimation(parent: _in, curve: Curves.easeOut);
    final pop = CurvedAnimation(parent: _in, curve: Curves.elasticOut, reverseCurve: Curves.easeIn);
    final bubble = Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (widget.icon != null) ...[
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: LoclColors.gradient, borderRadius: BorderRadius.circular(11)),
                child: Icon(widget.icon, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(widget.title, style: LoclType.heading.copyWith(fontSize: 17, color: const Color(0xFF111111)))),
          ]),
          const SizedBox(height: 6),
          Text(widget.text, style: LoclType.text.copyWith(fontSize: 14, height: 1.4, color: const Color(0xFF444444))),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _close,
              style: TextButton.styleFrom(foregroundColor: LoclColors.pink),
              child: Text('Verstanden', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.pink)),
            ),
          ),
        ]),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        // Abdunkeln mit Loch um das Element; Tipp irgendwo schließt.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _close,
            child: FadeTransition(
              opacity: fade,
              child: CustomPaint(painter: _HolePainter(hole: hole, circle: widget.circle)),
            ),
          ),
        ),
        // Pulsierender Ring um das Element.
        Positioned.fromRect(
          rect: hole.inflate(14),
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) {
                final t = _pulse.value;
                return FadeTransition(
                  opacity: fade,
                  child: CustomPaint(painter: _RingPainter(hole: hole, circle: widget.circle, t: t, offset: hole.inflate(14).topLeft)),
                );
              },
            ),
          ),
        ),
        // Sprechblase mit Spitze zum Element.
        Positioned(
          left: left,
          width: bw,
          top: below ? hole.bottom + 14 : null,
          bottom: below ? null : size.height - hole.top + 14,
          child: FadeTransition(
            opacity: fade,
            child: ScaleTransition(
              scale: pop,
              alignment: Alignment(arrowX / bw * 2 - 1, below ? -1 : 1),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (below) Padding(padding: EdgeInsets.only(left: arrowX - 9), child: CustomPaint(size: const Size(18, 9), painter: _Arrow(up: true))),
                bubble,
                if (!below) Padding(padding: EdgeInsets.only(left: arrowX - 9), child: CustomPaint(size: const Size(18, 9), painter: _Arrow(up: false))),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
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
