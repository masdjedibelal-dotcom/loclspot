import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../widgets/home_parts.dart' show placeColors;

/// Einführung in drei großen Schritten (Belal 13.12.: statt der kleinen
/// Erklärkarte im Feed). Einmal nach dem Onboarding, im dale-Look.
class TourScreen extends StatefulWidget {
  const TourScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<TourScreen> createState() => _TourScreenState();
}

class _TourStep {
  const _TourStep(this.bg, this.title, this.text, this.visual);
  final Color bg;
  final String title;
  final String text;
  final Widget visual;
}

class _TourScreenState extends State<TourScreen> {
  final _pages = PageController();
  int _i = 0;

  static const _steps = [
    _TourStep(LoclColors.lavender, 'Sieh, was gerade los ist', 'Freunde, Momente und volle Orte in deiner Nähe. Live.', _MapVisual()),
    _TourStep(LoclColors.butter, 'Mach mit oder starte was', 'Tennis, Kaffee, Flohmarkt: ein Tipp und du bist dabei.', _ActsVisual()),
    _TourStep(LoclColors.blush, 'Zeig, wo du bist', 'Poste Momente direkt vor Ort. Nach 24 Stunden sind sie weg.', _MomentVisual()),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_i == _steps.length - 1) {
      widget.onDone();
      return;
    }
    _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_i];
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      color: step.bg,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
              child: Row(children: [
                const DaleGlyph(size: 26),
                const SizedBox(width: 3),
                const DaleWordmark(size: 22),
                const Spacer(),
                TextButton(
                  onPressed: widget.onDone,
                  child: Text('Überspringen', style: LoclType.textStrong.copyWith(fontSize: 14, color: const Color(0xFF111111))),
                ),
              ]),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _i = i),
                children: [
                  for (final s in _steps)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: 340, child: s.visual)))),
                        const SizedBox(height: 18),
                        Text(s.title, style: LoclType.hero.copyWith(color: const Color(0xFF111111))),
                        const SizedBox(height: 10),
                        Text(s.text, style: LoclType.text.copyWith(fontSize: 17, color: const Color(0xFF444444))),
                      ]),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 18, 28, 20),
              child: Row(children: [
                for (var k = 0; k < _steps.length; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.only(right: 6),
                    width: k == _i ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: k == _i ? null : const Color(0x33111111),
                      gradient: k == _i ? LoclColors.gradient : null,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                const Spacer(),
                Material(
                  color: const Color(0xFF111111),
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: _next,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_i == _steps.length - 1 ? 'Los geht’s' : 'Weiter', style: LoclType.textStrong.copyWith(fontSize: 16, color: Colors.white)),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- Bilder

const _shadow = [BoxShadow(color: Color(0x22111111), blurRadius: 24, offset: Offset(0, 10))];

Widget _face(Color c, String l, {double size = 40}) => Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LoclColors.gradient),
      child: Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: c, border: Border.all(color: Colors.white, width: 2)),
        alignment: Alignment.center,
        child: Text(l, style: LoclType.textStrong.copyWith(fontSize: size * 0.36, color: const Color(0xFF111111))),
      ),
    );

Widget _pill(String t, {Color bg = Colors.white, Color fg = const Color(0xFF111111), IconData? icon, Color? iconBg}) => Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 14 : 5, 5, 14, 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), boxShadow: _shadow),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: iconBg ?? LoclColors.butter, shape: BoxShape.circle),
            child: Icon(icon, size: 16, color: fg),
          ),
          const SizedBox(width: 7),
        ],
        Text(t, style: LoclType.textStrong.copyWith(fontSize: 14, color: fg)),
      ]),
    );

/// Schritt 1: kleine Karte mit Pins, Freunden und Heatmap.
class _MapVisual extends StatelessWidget {
  const _MapVisual();
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 0.95,
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth, h = c.maxHeight;
          final (cafeBg, cafeFg) = placeColors('cafe');
          final (outBg, outFg) = placeColors('outdoor');
          return Container(
            decoration: BoxDecoration(color: const Color(0xFFF1ECFF), borderRadius: BorderRadius.circular(32), boxShadow: _shadow),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              // Straßen und Park
              Positioned(left: -20, right: -20, top: h * 0.42, child: Transform.rotate(angle: -0.18, child: Container(height: 10, color: Colors.white))),
              Positioned(top: -20, bottom: -20, left: w * 0.55, child: Transform.rotate(angle: 0.2, child: Container(width: 10, color: Colors.white))),
              Positioned(left: w * 0.05, top: h * 0.62, child: Container(width: w * 0.38, height: h * 0.28, decoration: BoxDecoration(color: const Color(0xFFC9F0DF), borderRadius: BorderRadius.circular(40)))),
              // Heat
              for (final (x, y, r) in [(0.62, 0.3, 70.0), (0.3, 0.5, 55.0)])
                Positioned(
                  left: w * x - r,
                  top: h * y - r,
                  child: Container(
                    width: r * 2,
                    height: r * 2,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x66E07A9A), Color(0x00E07A9A)])),
                  ),
                ),
              Positioned(left: w * 0.42, top: h * 0.12, child: _pill('Wird voll', icon: Icons.local_cafe_rounded, iconBg: cafeBg, fg: cafeFg)),
              Positioned(left: w * 0.08, top: h * 0.3, child: _pill('Paul ist da', bg: Colors.white)),
              Positioned(left: w * 0.06, top: h * 0.3 - 46, child: _face(LoclColors.ice, 'P', size: 44)),
              Positioned(left: w * 0.5, top: h * 0.56, child: _pill('Laufen · 18:30', icon: Icons.directions_run_rounded, iconBg: outBg, fg: outFg)),
              Positioned(left: w * 0.12, top: h * 0.74, child: _face(LoclColors.butter, 'L')),
              Positioned(left: w * 0.24, top: h * 0.78, child: _face(LoclColors.mintLight, 'S')),
              Positioned(right: 16, bottom: 16, child: Container(width: 14, height: 14, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LoclColors.gradient))),
            ]),
          );
        }),
      );
}

/// Schritt 2: drei schräge Aktivitätskarten.
class _ActsVisual extends StatelessWidget {
  const _ActsVisual();
  @override
  Widget build(BuildContext context) {
    Widget card(Color bg, IconData icon, String title, String meta, double angle, List<(Color, String)> faces) => Transform.rotate(
          angle: angle,
          child: Container(
            width: 270,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(26), boxShadow: _shadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Icon(icon, size: 20, color: const Color(0xFF111111)),
                const SizedBox(width: 6),
                Text(meta, style: LoclType.meta.copyWith(fontSize: 13, color: const Color(0xFF333333), fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 8),
              Text(title, style: LoclType.heading.copyWith(fontSize: 22, color: const Color(0xFF111111))),
              const SizedBox(height: 12),
              Row(children: [
                for (final (c, l) in faces) Padding(padding: const EdgeInsets.only(right: 2), child: _face(c, l, size: 32)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                  child: Text('Bin dabei', style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111))),
                ),
              ]),
            ]),
          ),
        );
    return SizedBox(
      height: 440,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        Positioned(top: 0, child: card(LoclColors.ice, Icons.sports_tennis_rounded, 'Tennis, wer spielt mit?', 'Heute 18:00', -0.08, [(LoclColors.butter, 'J')])),
        Positioned(top: 135, child: card(LoclColors.lavender, Icons.local_cafe_rounded, 'Kaffee & Quatschen', 'Jetzt', 0.05, [(LoclColors.blush, 'A'), (LoclColors.mintLight, 'T')])),
        Positioned(top: 270, child: card(LoclColors.mintLight, Icons.storefront_rounded, 'Flohmarkt am Sonntag', 'So 10:00', -0.04, [(LoclColors.ice, 'M')])),
      ]),
    );
  }
}

/// Schritt 3: Story-Kachel mit Verlaufsrand und Kamera.
class _MomentVisual extends StatelessWidget {
  const _MomentVisual();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 380,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          Transform.rotate(
            angle: -0.06,
            child: Container(
              width: 210,
              height: 320,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(gradient: LoclColors.gradient, borderRadius: BorderRadius.circular(30), boxShadow: _shadow),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFD08A), Color(0xFFE07A9A), Color(0xFF7564D8)]),
                ),
                child: Stack(children: [
                  const Positioned(left: 12, top: 12, child: _MiniHead()),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 16,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Sonnenuntergang am Flaucher', style: LoclType.heading.copyWith(fontSize: 19, color: Colors.white)),
                      const SizedBox(height: 4),
                      Text('vor 5 Min.', style: LoclType.meta.copyWith(fontSize: 13, color: Colors.white70)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          Positioned(
            right: 8,
            bottom: 18,
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(color: const Color(0xFF111111), shape: BoxShape.circle, boxShadow: _shadow, border: Border.all(color: Colors.white, width: 4)),
              child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 32),
            ),
          ),
          Positioned(right: 0, top: 8, child: _pill('24 Std.', icon: Icons.timer_outlined, iconBg: LoclColors.blush, fg: LoclColors.pink)),
        ]),
      );
}

class _MiniHead extends StatelessWidget {
  const _MiniHead();
  @override
  Widget build(BuildContext context) => Row(children: [
        _face(LoclColors.ice, 'P', size: 34),
        const SizedBox(width: 6),
        Text('Paul', style: LoclType.textStrong.copyWith(fontSize: 14, color: Colors.white)),
      ]);
}
