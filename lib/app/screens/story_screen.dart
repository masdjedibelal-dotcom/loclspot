import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';

/// App-Story vor dem Login (Belal 17.12.): nicht Funktionen aufzählen,
/// sondern erzählen, worum es geht. Sehen → Mitmachen → Connecten →
/// Dazugehören, danach folgt der Login als fünfter Schritt ("Erleben").
///
/// Belal 18.12.: moderner im Story-Stil. Jede Seite ist ein Münchner
/// Ortsfoto im Vollbild, darauf ein kleiner, ganzer App-Ausschnitt als
/// Sticker, Text weiß unten. Weiter per Tippen (links zurück), Wischen
/// geht auch, kein Weiter-Knopf. Entwurf:
/// https://claude.ai/artifact/SZVyH4qkHoVh5kLTtdrJ1t
///
/// Bilder: Gesichter der dale-Team-Profile und Ortsfotos von Wikimedia
/// Commons (Nachweis je Seite unten rechts). Keine Google-Fotos, die
/// dürfen nicht gespeichert werden.
class StoryScreen extends StatefulWidget {
  const StoryScreen({super.key, required this.onDone});

  /// Ende der Story oder "Überspringen": weiter zum Login.
  final VoidCallback onDone;

  /// Seiten der Story (ohne den Login am Ende).
  static const pageCount = 4;

  @override
  State<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends State<StoryScreen> {
  final _pages = PageController();
  int _index = 0;

  static const _content = [
    _StoryPage(
      photo: 'assets/story/bg/sehen.jpg',
      credit: 'Diliff · CC BY 2.5',
      kicker: 'Sehen',
      title: 'Sieh, was um dich los ist.',
      body: 'Momente, Aktivitäten, Events und die besten Spots. Alles auf einer Karte.',
      art: _MapArt(),
    ),
    _StoryPage(
      photo: 'assets/story/bg/mitmachen.jpg',
      credit: 'Thomas Ledl · CC BY 4.0',
      kicker: 'Mitmachen',
      title: 'Mach bei Aktivitäten mit.',
      body: 'Du siehst, wer sie gestartet hat und wer dabei ist. Oder du startest selbst eine.',
      art: _ActivityArt(),
    ),
    _StoryPage(
      photo: 'assets/story/bg/connecten.jpg',
      credit: 'Carsten Steger · CC BY-SA 4.0',
      kicker: 'Connecten',
      title: 'Triff Leute, die zu dir passen.',
      body: 'dale erkennt eure gemeinsamen Spots und Interessen.',
      art: _ConnectArt(),
    ),
    _StoryPage(
      photo: 'assets/story/bg/dazugehoeren.jpg',
      credit: 'Burkhard Mücke · CC BY-SA 4.0',
      kicker: 'Dazugehören',
      title: 'Finde deine Leute und Orte.',
      body: 'Communitys für deine Hobbys. Picks mit den besten Spots.',
      art: _CommunityArt(),
    ),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final to = _index + delta;
    if (to < 0) return;
    if (to >= StoryScreen.pageCount) {
      widget.onDone();
      return;
    }
    _pages.animateToPage(to, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: StoryType.night,
        body: LayoutBuilder(builder: (context, c) {
          return Stack(children: [
            // Tippen wie bei Storys: linkes Viertel zurück, sonst weiter.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _go(d.localPosition.dx < c.maxWidth * 0.25 ? -1 : 1),
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  for (final page in _content) page.withNext(() => _go(1)),
                ],
              ),
            ),
            // Fortschritt und Kopf liegen über allen Seiten.
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    for (var i = 0; i < StoryScreen.pageCount + 1; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          height: 3,
                          decoration: BoxDecoration(
                            color: i <= _index ? LoclColors.pureWhite : const Color(0x59FFFFFF),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 6),
                  Row(children: [
                    const DaleWordmark(size: 26, color: LoclColors.pureWhite, glyphColor: LoclColors.hotPink),
                    const Spacer(),
                    TextButton(
                      onPressed: widget.onDone,
                      style: TextButton.styleFrom(foregroundColor: LoclColors.pureWhite, minimumSize: const Size(44, 44)),
                      child: Text('Überspringen', style: LoclType.textStrong.copyWith(color: LoclColors.pureWhite)),
                    ),
                  ]),
                ]),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

/// Große, klare Schrift für die Story (Belal 17.12.: "schöner, dicker,
/// klarer"). Immer hell auf dunklem Foto, unabhängig vom Dunkelmodus.
class StoryType {
  StoryType._();
  static const night = Color(0xFF0A080E);
  static TextStyle get kicker => LoclType.textStrong.copyWith(
      fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: const Color(0xFFFF8FB1));
  static TextStyle get title =>
      LoclType.title.copyWith(fontSize: 40, height: 1.02, letterSpacing: -1.2, color: LoclColors.pureWhite);
  static TextStyle get body =>
      LoclType.text.copyWith(fontSize: 20, height: 1.4, fontWeight: FontWeight.w600, color: const Color(0xEBFFFFFF));
  static TextStyle get hint => LoclType.textStrong.copyWith(fontSize: 14, color: const Color(0x99FFFFFF));
}

/// Vollbild-Foto mit Verlauf: oben leicht dunkel für Fortschritt und Kopf,
/// unten fast schwarz für den Text.
class StoryBackdrop extends StatelessWidget {
  const StoryBackdrop({super.key, required this.photo, required this.credit, this.creditTop = false});
  final String photo;
  final String credit;

  /// Nachweis oben rechts statt unten (wenn unten Knöpfe stehen).
  final bool creditTop;

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      ExcludeSemantics(child: Image.asset(photo, fit: BoxFit.cover)),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.2, 0.42, 0.68, 1],
            colors: [Color(0x8C000000), Color(0x1A000000), Color(0x26000000), Color(0xE00A080E), Color(0xF50A080E)],
          ),
        ),
      ),
      Positioned(
        right: 14,
        bottom: creditTop ? null : 8,
        top: creditTop ? 22 : null,
        child: SafeArea(
          top: creditTop,
          bottom: !creditTop,
          child: Text('Foto: $credit · Wikimedia Commons',
              style: TextStyle(fontFamily: LoclType.body, fontSize: 9, fontWeight: FontWeight.w600, color: const Color(0x73FFFFFF))),
        ),
      ),
    ]);
  }
}

class _StoryPage extends StatelessWidget {
  const _StoryPage({
    required this.photo,
    required this.credit,
    required this.kicker,
    required this.title,
    required this.body,
    required this.art,
    this.onNext,
  });
  final String photo;
  final String credit;
  final String kicker;
  final String title;
  final String body;
  final Widget art;
  final VoidCallback? onNext;

  _StoryPage withNext(VoidCallback next) =>
      _StoryPage(photo: photo, credit: credit, kicker: kicker, title: title, body: body, art: art, onNext: next);

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      StoryBackdrop(photo: photo, credit: credit),
      SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Platz für Fortschritt und Kopf darüber.
          const SizedBox(height: 70),
          // Der Sticker ist für 390 × 320 gezeichnet und wird nur kleiner,
          // nie abgeschnitten.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(width: _artW, height: _artH, child: ExcludeSemantics(child: art)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 8, 26, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kicker.toUpperCase(), style: StoryType.kicker),
              const SizedBox(height: 8),
              Semantics(header: true, child: Text(title, style: StoryType.title)),
              const SizedBox(height: 12),
              Text(body, style: StoryType.body),
              const SizedBox(height: 18),
              Semantics(
                button: true,
                label: 'Weiter',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onNext,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('Tippen für weiter', style: StoryType.hint),
                      const SizedBox(width: 6),
                      Text('›', style: StoryType.hint.copyWith(fontSize: 22, height: 1)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }
}

const double _artW = 390;
const double _artH = 320;

// ---------------------------------------------------------------- Bausteine

// Feste Farben: die Sticker liegen immer auf einem dunklen Foto.
const _ink = Color(0xFF14121A);
const _muted = Color(0xFF6B6575);
const _white = LoclColors.pureWhite;

const _faces = (
  aylin: 'assets/story/aylin.jpg',
  lena: 'assets/story/lena.jpg',
  finn: 'assets/story/finn.jpg',
  clara: 'assets/story/clara.jpg',
  max: 'assets/story/max.jpg',
  sophie: 'assets/story/sophie.jpg',
);

const _photos = (
  biergarten: 'assets/story/biergarten.jpg',
  frauenkirche: 'assets/story/frauenkirche.jpg',
  brandhorst: 'assets/story/brandhorst.jpg',
  kino: 'assets/story/cityKino.jpg',
  park: 'assets/story/luitpoldpark.jpg',
  loewenbraeu: 'assets/story/loewenbraeu.jpg',
  museum: 'assets/story/deutschesmuseum.jpg',
);

const _shadow = [BoxShadow(color: Color(0x59000000), blurRadius: 22, offset: Offset(0, 8))];

Widget _img(String path, double w, double h, {double radius = 0}) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(path, width: w, height: h, fit: BoxFit.cover, cacheWidth: (w * 3).round()),
    );

Widget _face(String path, double size, {Color ring = _white}) => Container(
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring, width: 2)),
      child: ClipOval(child: Image.asset(path, width: size, height: size, fit: BoxFit.cover, cacheWidth: (size * 3).round())),
    );

/// Überlappende Gesichter (je 30 % übereinander).
Widget _faces3(List<String> paths, double size) {
  final d = size + 4; // mit Rand
  final step = d * 0.7;
  return SizedBox(
    width: d + step * (paths.length - 1),
    height: d,
    child: Stack(children: [
      for (var i = 0; i < paths.length; i++) Positioned(left: step * i, top: 0, child: _face(paths[i], size)),
    ]),
  );
}

TextStyle _t(double size, FontWeight w, {Color color = _ink, String? family, double? height}) =>
    TextStyle(fontFamily: family ?? LoclType.body, fontSize: size, fontWeight: w, color: color, height: height);

/// Pille mit Text (Beschriftung an Pins).
Widget _label(String text, Color bg, {Color fg = _white}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), boxShadow: _shadow),
      child: Text(text, maxLines: 1, style: _t(12, FontWeight.w800, color: fg, height: 1.2)),
    );

/// Weiße Sticker-Karte.
Widget _card({required Widget child, double? width, EdgeInsets padding = const EdgeInsets.all(16)}) => Container(
      width: width,
      padding: padding,
      decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(24), boxShadow: _shadow),
      child: child,
    );

Widget _tilt(double turns, Widget child) => Transform.rotate(angle: turns, child: child);

Widget _pin(Widget pin, Widget label) =>
    Column(mainAxisSize: MainAxisSize.min, children: [pin, const SizedBox(height: 5), label]);

// ---------------------------------------------------------------- 1 Sehen

class _MapArt extends StatelessWidget {
  const _MapArt();

  @override
  Widget build(BuildContext context) {
    final moment = Container(
      width: 74,
      height: 74,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: LoclColors.hotPink, width: 3),
        boxShadow: _shadow,
      ),
      child: _img(_photos.biergarten, 68, 68, radius: 19),
    );
    final activity = Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
      decoration: BoxDecoration(color: LoclColors.activity, borderRadius: BorderRadius.circular(999), boxShadow: _shadow),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _faces3([_faces.aylin, _faces.finn], 26),
        const SizedBox(width: 6),
        Text('+2', style: _t(15, FontWeight.w800, color: _white)),
      ]),
    );
    final event = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(16), boxShadow: _shadow),
      child: Column(children: [
        Text('Konzert', style: _t(15, FontWeight.w800)),
        Text('heute 20 Uhr', style: _t(12, FontWeight.w600, color: _muted)),
      ]),
    );
    final top = Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: LoclColors.sun, width: 3), boxShadow: _shadow),
      child: ClipOval(child: Image.asset(_photos.loewenbraeu, fit: BoxFit.cover, cacheWidth: 180)),
    );
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: 190 - 23, top: 120, child: Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: LoclColors.sky,
          border: Border.all(color: _white, width: 3),
          boxShadow: [
            BoxShadow(color: LoclColors.sky.withValues(alpha: 0.30), spreadRadius: 12),
            BoxShadow(color: LoclColors.sky.withValues(alpha: 0.14), spreadRadius: 26),
          ],
        ),
        child: Text('Du', style: _t(15, FontWeight.w800, color: _white)),
      )),
      Positioned(left: 30, top: 14, child: _tilt(-0.09, _pin(moment, _label('Moment · 5 Min.', LoclColors.hotPink, fg: _ink)))),
      Positioned(right: 24, top: 52, child: _tilt(0.07, _pin(activity, _label('Aktivität · 18:30', LoclColors.activity)))),
      Positioned(left: 44, top: 170, child: _tilt(0.05, _pin(event, _label('Event', LoclColors.sky, fg: _ink)))),
      Positioned(right: 44, top: 186, child: _tilt(-0.05, _pin(top, _label('Top Spot', LoclColors.sun, fg: _ink)))),
    ]);
  }
}

// ---------------------------------------------------------------- 2 Mitmachen

class _ActivityArt extends StatelessWidget {
  const _ActivityArt();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: _tilt(
        -0.035,
        _card(
          width: 290,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('AKTIVITÄT · HEUTE 18:30', style: _t(12, FontWeight.w800, color: LoclColors.activity)),
            const SizedBox(height: 4),
            Text('Feierabend am Chinaturm', style: _t(25, FontWeight.w800, family: LoclType.display, height: 1.05)),
            const SizedBox(height: 12),
            Row(children: [
              _face(_faces.aylin, 30, ring: LoclColors.activity),
              const SizedBox(width: 8),
              Text('Aylin', style: _t(15, FontWeight.w800)),
              Text(' hat gestartet', style: _t(15, FontWeight.w600, color: _muted)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _faces3([_faces.aylin, _faces.lena, _faces.finn, _faces.clara], 30),
              const Spacer(),
              Text('4 dabei', style: _t(14, FontWeight.w800, color: _muted)),
            ]),
            const SizedBox(height: 14),
            Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: LoclColors.activity, borderRadius: BorderRadius.circular(999)),
              child: Text('Bin dabei', style: _t(16, FontWeight.w800, color: _white)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 3 Connecten

class _ConnectArt extends StatelessWidget {
  const _ConnectArt();

  Widget _spot(String photo, String name, double turns) => _tilt(
        turns,
        Container(
          width: 92,
          padding: const EdgeInsets.fromLTRB(5, 5, 5, 7),
          decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(16), boxShadow: _shadow),
          child: Column(children: [
            _img(photo, 82, 70, radius: 12),
            const SizedBox(height: 5),
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(11, FontWeight.w800)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(
        left: 70,
        top: 8,
        child: _tilt(
          -0.1,
          Container(
            width: 86,
            height: 86,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: LoclColors.sun, shape: BoxShape.circle, border: Border.all(color: _white, width: 3), boxShadow: _shadow),
            child: Text('Du', style: _t(28, FontWeight.w800, family: LoclType.display)),
          ),
        ),
      ),
      Positioned(
        right: 66,
        top: 0,
        child: _tilt(
          0.08,
          Column(children: [
            DecoratedBox(decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: _shadow), child: _face(_faces.lena, 92, ring: _white)),
            const SizedBox(height: 4),
            Text('Lena', style: _t(15, FontWeight.w800, color: _white)),
          ]),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 132,
        child: Center(
          child: _tilt(
            -0.03,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(color: LoclColors.mint, borderRadius: BorderRadius.circular(999), boxShadow: _shadow),
              child: Text('5 Gemeinsamkeiten', style: _t(17, FontWeight.w800)),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 194,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _spot(_photos.kino, 'City Kino', -0.07),
          const SizedBox(width: 10),
          _spot(_photos.park, 'Luitpoldpark', 0.03),
          const SizedBox(width: 10),
          _spot(_photos.brandhorst, 'Brandhorst', 0.08),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- 4 Dazugehören

class _CommunityArt extends StatelessWidget {
  const _CommunityArt();

  @override
  Widget build(BuildContext context) {
    final community = _card(
      width: 200,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('COMMUNITY', style: _t(12, FontWeight.w800, color: LoclColors.pink)),
        const SizedBox(height: 2),
        Text('Kultur & Kino', style: _t(21, FontWeight.w800, family: LoclType.display)),
        const SizedBox(height: 10),
        Row(children: [
          _faces3([_faces.clara, _faces.max, _faces.sophie], 24),
          const SizedBox(width: 6),
          Text('27 Mitglieder', style: _t(12, FontWeight.w800, color: _muted)),
        ]),
        const SizedBox(height: 12),
        Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(999)),
          child: Text('Beitreten', style: _t(14, FontWeight.w800, color: _white)),
        ),
      ]),
    );
    final pick = _card(
      width: 184,
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Column(children: [
            Row(children: [_img(_photos.park, 80, 58), const SizedBox(width: 4), _img(_photos.biergarten, 80, 58)]),
            const SizedBox(height: 4),
            Row(children: [_img(_photos.frauenkirche, 80, 58), const SizedBox(width: 4), _img(_photos.museum, 80, 58)]),
          ]),
        ),
        const SizedBox(height: 8),
        Text('PICK · 4 SPOTS', style: _t(12, FontWeight.w800, color: LoclColors.mint)),
        Text('Sonntag draußen', style: _t(18, FontWeight.w800, family: LoclType.display)),
      ]),
    );
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: 22, top: 4, child: _tilt(-0.1, community)),
      Positioned(right: 20, top: 96, child: _tilt(0.085, pick)),
    ]);
  }
}
