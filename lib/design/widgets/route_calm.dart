import 'dart:async';
import 'package:flutter/widgets.dart';

/// Ruckeln beim Seitenwechsel (Belal 14.12. abends, Build 74): Während eine
/// Seite hineinfährt, hinausfährt oder von einer anderen überdeckt bzw.
/// wieder freigelegt wird, soll pro Bild so wenig Arbeit wie möglich anfallen.
/// Diese Hilfen sagen, ob die eigene Seite gerade "ruhig" ist.

/// Die eigene Seite fährt nicht selbst (rein/raus) und wird nicht gerade
/// überdeckt oder freigelegt. Sagt nichts darüber, ob ein Blatt darüber liegt.
bool routeSettled(ModalRoute<dynamic>? route) {
  if (route == null) return true;
  final a = route.animation, s = route.secondaryAnimation;
  return (a == null || a.status == AnimationStatus.completed) && (s == null || s.status == AnimationStatus.dismissed);
}

/// Hört auf die Übergänge der eigenen Seite. [onChange] kommt bei jedem
/// Wechsel des Zustands (Start/Ende eines Übergangs).
class RouteMotionWatcher {
  RouteMotionWatcher(this.onChange);
  final VoidCallback onChange;
  ModalRoute<dynamic>? _route;
  Animation<double>? _a, _s;

  ModalRoute<dynamic>? get route => _route;
  bool get settled => routeSettled(_route);

  /// In didChangeDependencies aufrufen.
  void attach(ModalRoute<dynamic>? route) {
    if (identical(route, _route) && identical(route?.animation, _a) && identical(route?.secondaryAnimation, _s)) return;
    detach();
    _route = route;
    _a = route?.animation?..addStatusListener(_status);
    _s = route?.secondaryAnimation?..addStatusListener(_status);
  }

  void _status(AnimationStatus _) => onChange();

  void detach() {
    _a?.removeStatusListener(_status);
    _s?.removeStatusListener(_status);
    _a = _s = null;
    _route = null;
  }
}

/// Baut [builder] mit `settled = true`, sobald die Seite ruhig oben liegt,
/// und mit `false` während Übergängen. Für teure Effekte (Unschärfe), die
/// in den Übergangsbildern weggelassen werden.
class RouteSettledBuilder extends StatefulWidget {
  const RouteSettledBuilder({super.key, required this.builder});
  final Widget Function(BuildContext context, bool settled) builder;

  @override
  State<RouteSettledBuilder> createState() => _RouteSettledBuilderState();
}

class _RouteSettledBuilderState extends State<RouteSettledBuilder> {
  late final _watch = RouteMotionWatcher(_changed);
  bool _settled = true;

  void _changed() {
    final s = _watch.settled;
    if (s != _settled && mounted) setState(() => _settled = s);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watch.attach(ModalRoute.of(context));
    _settled = _watch.settled;
  }

  @override
  void dispose() {
    _watch.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _settled);
}

/// Paket 1 (15.12.): Wartet, bis die eigene Seite fertig hereingefahren ist
/// (höchstens 0,9 s). Geladene Daten dann erst zeigen, damit sich mitten in
/// der Animation nichts verschiebt.
Future<void> afterRouteTransition(BuildContext context) async {
  final a = ModalRoute.of(context)?.animation;
  if (a == null || a.status == AnimationStatus.completed) return;
  final done = Completer<void>();
  void l(AnimationStatus s) {
    if ((s == AnimationStatus.completed || s == AnimationStatus.dismissed) && !done.isCompleted) done.complete();
  }

  a.addStatusListener(l);
  await done.future.timeout(const Duration(milliseconds: 900), onTimeout: () {});
  a.removeStatusListener(l);
}
