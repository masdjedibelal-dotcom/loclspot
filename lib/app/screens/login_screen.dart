import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../widgets/login_options.dart';

/// Einstieg: Apple, Google oder erst mal umschauen.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  /// In Widget-Tests aus (Endlos-Animationen blockieren pumpAndSettle).
  static bool animate = true;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: Column(children: [
          // Logo oben links, wie die Navigation der Webseite.
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 8, 22, 0),
            child: Row(children: [DaleGlyph(size: 34), SizedBox(width: 4), DaleWordmark(size: 28)]),
          ),
          const Expanded(child: _Stage()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                header: true,
                label: 'Einfach wieder was erleben.',
                excludeSemantics: true,
                child: Text.rich(TextSpan(style: LoclType.hero, children: const [
                  TextSpan(text: 'Einfach wieder\n'),
                  WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: _PopWord()),
                ])),
              ),
              const SizedBox(height: 10),
              // Belal 15.12.: der Kern von dale, direkt unter dem Motto.
              Text('Online finden, offline erleben.', style: LoclType.textStrong.copyWith(fontSize: 17)),
              const SizedBox(height: 6),
              Text('dale zeigt dir, was um dich herum los ist, und bringt dich mit Leuten zusammen, um es gemeinsam zu erleben.',
                  style: LoclType.text.copyWith(color: LoclColors.grey, height: 1.4)),
              const SizedBox(height: 20),
              LoginOptions(onDone: widget.onDone),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// „was erleben.“ springt beim Öffnen pink auf (wie auf der Webseite).
class _PopWord extends StatefulWidget {
  const _PopWord();
  @override
  State<_PopWord> createState() => _PopWordState();
}

class _PopWordState extends State<_PopWord> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  @override
  void initState() {
    super.initState();
    if (!LoginScreen.animate) {
      _c.value = 1;
      return;
    }
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _c, curve: const Cubic(.2, 1.6, .4, 1));
    return AnimatedBuilder(
      animation: curve,
      builder: (_, child) => Opacity(
        opacity: _c.value,
        child: Transform.rotate(
          angle: (1 - curve.value) * -0.24,
          child: Transform.scale(scale: 0.2 + 0.8 * curve.value, alignment: const Alignment(0, 0.6), child: child),
        ),
      ),
      child: Text('was erleben.', style: LoclType.hero.copyWith(color: LoclColors.pink)),
    );
  }
}

/// Zwei schräge Laufbänder mit Aktivitäten und schwebende Sticker zum Ziehen.
class _Stage extends StatefulWidget {
  const _Stage();
  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(seconds: 36))..repeat();
  final _drag = <int, Offset>{};
  final _keys = [GlobalKey(), GlobalKey()];
  final _rowW = [1000.0, 1000.0];

  void _measure() {
    for (var k = 0; k < 2; k++) {
      final w = _keys[k].currentContext?.size?.width;
      if (w != null && w > 0 && w != _rowW[k]) setState(() => _rowW[k] = w);
    }
  }

  static const _row1 = [
    (DaleIcons.cafe, 'Kaffee um die Ecke', false),
    (DaleIcons.sport, 'Beachvolleyball', false),
    (DaleIcons.bar, 'Feierabendbier', false),
    (DaleIcons.event, 'Konzert heute', false),
    (DaleIcons.outdoor, 'Wandern am Sonntag', false),
    (DaleIcons.food, 'Ramen mit Neuen', false),
  ];
  static const _row2 = [
    (DaleIcons.activity, 'Spieleabend', false),
    (DaleIcons.walk, 'Spaziergang', true),
    (DaleIcons.nightlife, 'Techno am Samstag', false),
    (DaleIcons.friends, 'Neu in der Stadt', false),
    (DaleIcons.sport, 'Bouldern', true),
    (DaleIcons.live, 'Jetzt los', true),
  ];
  // Symbol, Farbe, Drehung, x (0..1), y (0..1), Bob-Phase
  static const _stickers = [
    (DaleIcons.cafe, LoclColors.pink, -0.14, 0.0, 0.04, 0.0),
    (DaleIcons.bar, LoclColors.mint, 0.2, 0.8, 0.0, 0.33),
    (DaleIcons.friends, LoclColors.violet, 0.1, 0.06, 0.74, 0.66),
    (DaleIcons.event, LoclColors.violet, -0.17, 0.78, 0.7, 0.5),
  ];

  @override
  void initState() {
    super.initState();
    if (!LoginScreen.animate) _t.stop();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _measure(); });
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Widget _chip(IconData icon, String label, bool dark) => Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.fromLTRB(10, 9, 16, 9),
        decoration: BoxDecoration(color: dark ? const Color(0xFF111111) : LoclColors.cream, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          DaleIcon(icon, size: 24, color: dark ? Colors.white : LoclColors.ink),
          const SizedBox(width: 8),
          Text(label, style: LoclType.textStrong.copyWith(fontSize: 15, color: dark ? Colors.white : LoclColors.ink)),
        ]),
      );

  Widget _band(List<(IconData, String, bool)> items, int k, {required bool reverse}) {
    Widget row({Key? key}) => Row(key: key, mainAxisSize: MainAxisSize.min, children: [for (final (i, l, d) in items) _chip(i, l, d)]);
    return SizedBox(
      height: 46,
      child: OverflowBox(
        alignment: Alignment.centerLeft,
        maxWidth: double.infinity,
        child: AnimatedBuilder(
          animation: _t,
          builder: (_, child) {
            // Eine Reihe weit verschieben, dann von vorn: läuft nahtlos.
            final v = reverse ? 1 - _t.value : _t.value;
            return Transform.translate(offset: Offset(-v * _rowW[k], 0), child: child);
          },
          child: Row(mainAxisSize: MainAxisSize.min, children: [row(key: _keys[k]), row(), row()]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      return ExcludeSemantics(
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned(
            left: -30,
            right: -30,
            top: c.maxHeight * 0.32,
            child: Transform.rotate(
              angle: -0.07,
              child: Column(children: [
                _band(_row1, 0, reverse: false),
                const SizedBox(height: 10),
                _band(_row2, 1, reverse: true),
              ]),
            ),
          ),
          for (final (i, (icon, color, angle, x, y, phase)) in _stickers.indexed)
            Positioned(
              left: x * c.maxWidth + (_drag[i]?.dx ?? 0),
              top: y * c.maxHeight + (_drag[i]?.dy ?? 0),
              child: GestureDetector(
                onPanUpdate: (d) => setState(() => _drag[i] = (_drag[i] ?? Offset.zero) + d.delta),
                child: AnimatedBuilder(
                  animation: _t,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(0, -6 + 6 * math.cos((_t.value * 6 + phase) * 2 * math.pi)),
                    child: child,
                  ),
                  child: Transform.rotate(
                    angle: angle,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 12))], shape: BoxShape.circle),
                      child: DaleIcon(icon, size: 66, color: color),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
    });
  }
}

