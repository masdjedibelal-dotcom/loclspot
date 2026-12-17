import 'package:flutter/material.dart';
import '../../design/locl_design.dart';

/// App-Story vor dem Login (Belal 17.12.): nicht Funktionen aufzählen,
/// sondern erzählen, worum es geht. Sehen → Mitmachen → Connecten →
/// Dazugehören, danach folgt der Login als fünfter Schritt ("Erleben").
/// Abgenommener Entwurf: https://claude.ai/artifact/E5eFrNBypRp5AxqosT6D31
///
/// Bilder: Gesichter der dale-Team-Profile und Ortsfotos von Wikimedia
/// Commons (Nachweise auf der Website unter /bildnachweise). Keine
/// Google-Fotos, die dürfen nicht gespeichert werden.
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

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_index >= StoryScreen.pageCount - 1) {
      widget.onDone();
      return;
    }
    _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
            child: Column(children: [
              // Fortschritt über alle fünf Schritte, der Login ist der fünfte.
              Row(children: [
                for (var i = 0; i < StoryScreen.pageCount + 1; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= _index ? LoclColors.ink : LoclColors.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const DaleWordmark(size: 26),
                const Spacer(),
                TextButton(
                  onPressed: widget.onDone,
                  style: TextButton.styleFrom(foregroundColor: LoclColors.grey, minimumSize: const Size(44, 44)),
                  child: Text('Überspringen', style: LoclType.textStrong.copyWith(color: LoclColors.grey)),
                ),
              ]),
            ]),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) => setState(() => _index = i),
              children: const [
                _StoryPage(
                  kicker: 'Sehen',
                  title: 'Sieh, was um dich los ist.',
                  body: 'Momente, Aktivitäten, Events und die besten Spots. Alles, was gerade um dich los ist.',
                  art: _MapArt(),
                ),
                _StoryPage(
                  kicker: 'Mitmachen',
                  title: 'Mach bei Aktivitäten mit.',
                  body: 'Du siehst, wer sie gestartet hat und wer dabei ist. Oder du startest selbst eine.',
                  art: _ActivityArt(),
                ),
                _StoryPage(
                  kicker: 'Connecten',
                  title: 'Triff Leute, die zu dir passen.',
                  body: 'dale erkennt eure gemeinsamen Spots und Interessen. Passt es, connectet ihr euch.',
                  art: _ConnectArt(),
                ),
                _StoryPage(
                  kicker: 'Dazugehören',
                  title: 'Finde deine Leute und Orte.',
                  body: 'Communitys für deine Hobbys. Listen mit den besten Spots.',
                  art: _CommunityArt(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: LoclButton(label: 'Weiter', variant: LoclButtonVariant.dark, expand: true, height: 56, onPressed: _next),
          ),
        ]),
      ),
    );
  }
}

/// Große, klare Schrift für Story und Einstieg (Belal 17.12.: "schöner,
/// dicker, klarer"). Titel 40 extra fett, Text 20 halbfett in Tinte.
class StoryType {
  StoryType._();
  static TextStyle get kicker => LoclType.textStrong.copyWith(
      fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: LoclColors.pink);
  static TextStyle get title => LoclType.title.copyWith(fontSize: 40, height: 1.02, letterSpacing: -1.2);
  static TextStyle get body => LoclType.text.copyWith(fontSize: 20, height: 1.4, fontWeight: FontWeight.w600);
}

class _StoryPage extends StatelessWidget {
  const _StoryPage({required this.kicker, required this.title, required this.body, required this.art});
  final String kicker;
  final String title;
  final String body;
  final Widget art;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Das Bild ist für 390 × 400 gezeichnet und passt sich dem Platz an,
      // der Text darunter bekommt immer seine volle Höhe.
      Expanded(
        child: ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            child: SizedBox(width: _artW, height: _artH, child: ExcludeSemantics(child: art)),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(kicker.toUpperCase(), style: StoryType.kicker),
          const SizedBox(height: 10),
          Semantics(header: true, child: Text(title, style: StoryType.title)),
          const SizedBox(height: 12),
          Text(body, style: StoryType.body),
        ]),
      ),
    ]);
  }
}

const double _artW = 390;
const double _artH = 400;

// ---------------------------------------------------------------- Bausteine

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

Widget _img(String path, double w, double h, {double radius = 0}) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(path, width: w, height: h, fit: BoxFit.cover, cacheWidth: (w * 3).round()),
    );

Widget _face(String path, double size) => Container(
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: LoclColors.pureWhite, width: 2)),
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

/// Kleine Pille mit Text (Beschriftung an Pins, Hinweise).
Widget _tag(String text, Color bg, Color fg, {double size = 11, EdgeInsets? padding}) => Container(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x24000000), blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Text(text,
          maxLines: 1,
          style: TextStyle(fontFamily: LoclType.body, fontSize: size, fontWeight: FontWeight.w800, color: fg, height: 1.2)),
    );

Widget _chip(String text, Color bg, Color fg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontFamily: LoclType.body, fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
    );

/// Pin mit Beschriftung darunter, mittig auf [x] gesetzt.
Widget _at(double x, double y, Widget child, {double width = 170}) => Positioned(
      left: x - width / 2,
      top: y,
      width: width,
      child: Column(mainAxisSize: MainAxisSize.min, children: [child]),
    );

const _shadow = [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 5))];

Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(16), double radius = 24}) => Container(
      padding: padding,
      decoration: BoxDecoration(
        color: LoclColors.card,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 30, offset: Offset(0, 12))],
      ),
      child: child,
    );

/// Kleine Quellenzeile für die Ortsfotos.
Widget _credit() => Positioned(
      right: 10,
      bottom: 6,
      child: Text('Fotos: Wikimedia Commons',
          style: TextStyle(fontFamily: LoclType.body, fontSize: 9, fontWeight: FontWeight.w600, color: LoclColors.grey)),
    );

TextStyle _t(double size, FontWeight w, {Color? color, String? family, double? height}) =>
    TextStyle(fontFamily: family ?? LoclType.body, fontSize: size, fontWeight: w, color: color ?? LoclColors.ink, height: height);

// ---------------------------------------------------------------- 1 Sehen

class _MapArt extends StatelessWidget {
  const _MapArt();

  Widget _moment(String photo, String label) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: LoclColors.hotPink, borderRadius: BorderRadius.circular(16), boxShadow: _shadow),
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: LoclColors.pureWhite, width: 2), borderRadius: BorderRadius.circular(13)),
            child: _img(photo, 50, 64, radius: 11),
          ),
        ),
        const SizedBox(height: 4),
        _tag(label, LoclColors.hotPink, const Color(0xFF111111)),
      ]);

  Widget _activity(String a, String b, String label) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
          decoration: BoxDecoration(color: LoclColors.activity, borderRadius: BorderRadius.circular(999), boxShadow: _shadow),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _faces3([a, b], 28),
            const SizedBox(width: 6),
            Text('+2', style: _t(12, FontWeight.w800, color: LoclColors.pureWhite)),
          ]),
        ),
        const SizedBox(height: 4),
        _tag(label, LoclColors.activity, LoclColors.pureWhite),
      ]);

  Widget _place(String photo, Color ring, String label, Color labelBg, Color labelFg, {double size = 44}) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ring, width: 3),
            boxShadow: const [BoxShadow(color: Color(0xFFFFFFFF), spreadRadius: 2), ..._shadow],
          ),
          child: ClipOval(child: Image.asset(photo, width: size, height: size, fit: BoxFit.cover, cacheWidth: (size * 3).round())),
        ),
        const SizedBox(height: 4),
        _tag(label, labelBg, labelFg),
      ]);

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.hardEdge, children: [
      const Positioned.fill(child: CustomPaint(painter: _MapPainter())),
      // Du in der Mitte, mit Umkreis.
      Positioned(
        left: 285 - 75,
        top: 207 - 75,
        child: Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, color: LoclColors.pink.withValues(alpha: 0.10))),
      ),
      Positioned(
        left: 285 - 15,
        top: 207 - 15,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: LoclColors.pink,
            border: Border.all(color: LoclColors.pureWhite, width: 4),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
        ),
      ),
      Positioned(
        left: 14,
        top: 12,
        child: Row(children: [
          _chip('Momente', LoclColors.hotPink, const Color(0xFF111111)),
          const SizedBox(width: 6),
          _chip('Aktivitäten', LoclColors.activity, LoclColors.pureWhite),
          const SizedBox(width: 6),
          _chip('Events', LoclColors.pink, LoclColors.pureWhite),
          const SizedBox(width: 6),
          _chip('Top Spots', const Color(0xFF111111), LoclColors.pureWhite),
        ]),
      ),
      _at(70, 62, _moment(_photos.biergarten, 'vor 5 Min')),
      _at(232, 64, _activity(_faces.aylin, _faces.finn, 'Biergarten · heute 18:30')),
      _at(185, 150, _moment(_photos.loewenbraeu, 'vor 12 Min')),
      _at(325, 118, _place(_photos.brandhorst, LoclColors.pink, 'Event · Mi 17:00', LoclColors.pink, LoclColors.pureWhite, size: 46)),
      _at(92, 250, _activity(_faces.lena, _faces.clara, 'Padel · heute 19:00')),
      _at(222, 300, _place(_photos.museum, const Color(0xFF111111), 'Top Spot · Museum', const Color(0xFF111111), LoclColors.pureWhite)),
      _at(340, 262, _place(_photos.frauenkirche, const Color(0xFF111111), 'Top Spot', const Color(0xFF111111), LoclColors.pureWhite, size: 42), width: 100),
      _credit(),
    ]);
  }
}

/// Gezeichnete Stadtkarte im dale-Kartenstil (lila Grund, weiße Straßen).
class _MapPainter extends CustomPainter {
  const _MapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dark = LoclColors.dark;
    canvas.drawRect(Offset.zero & size, Paint()..color = dark ? const Color(0xFF1E1A2B) : const Color(0xFFF1ECFB));
    final park = Paint()..color = dark ? const Color(0xFF1F3A31) : const Color(0xFFCDEFE0);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(20, 330, 90, 50), const Radius.circular(10)), park);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(140, 205, 60, 40), const Radius.circular(10)), park);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(300, 330, 80, 60), const Radius.circular(10)), park);
    final river = Paint()
      ..color = dark ? const Color(0xFF203A4F) : const Color(0xFFBFE3F7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16;
    canvas.drawPath(Path()..moveTo(372, -10)..cubicTo(400, 120, 350, 260, 380, 420), river);
    final street = Paint()
      ..color = dark ? const Color(0xFF2E2840) : const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    street.strokeWidth = 7;
    for (final p in [
      [const Offset(-10, 120), const Offset(400, 70)],
      [const Offset(-10, 300), const Offset(400, 250)],
      [const Offset(90, -10), const Offset(140, 420)],
      [const Offset(270, -10), const Offset(230, 420)],
    ]) {
      canvas.drawLine(p[0], p[1], street);
    }
    canvas.drawPath(Path()..moveTo(-10, 395)..cubicTo(120, 365, 250, 415, 400, 375), street);
    street.strokeWidth = 3;
    for (final p in [
      [const Offset(-10, 200), const Offset(400, 165)],
      [const Offset(40, -10), const Offset(60, 420)],
      [const Offset(330, -10), const Offset(340, 420)],
      [const Offset(180, -10), const Offset(190, 420)],
    ]) {
      canvas.drawLine(p[0], p[1], street);
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => false;
}

// ---------------------------------------------------------------- 2 Mitmachen

class _ActivityArt extends StatelessWidget {
  const _ActivityArt();

  @override
  Widget build(BuildContext context) {
    final people = [('Aylin', _faces.aylin), ('Lena', _faces.lena), ('Finn', _faces.finn), ('Clara', _faces.clara)];
    return Stack(children: [
      Positioned.fill(child: ColoredBox(color: LoclColors.dark ? const Color(0xFF1E1A2B) : const Color(0xFFF2EEFC))),
      Positioned(
        left: 40,
        right: 40,
        top: 16,
        child: Container(
          decoration: BoxDecoration(
            color: LoclColors.card,
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [BoxShadow(color: Color(0x383C2878), blurRadius: 34, offset: Offset(0, 14))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              _img(_photos.biergarten, 310, 150),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x99000000)]),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('AKTIVITÄT · HEUTE 18:30', style: _t(11, FontWeight.w800, color: LoclColors.pureWhite)),
                  const SizedBox(height: 3),
                  Text('Feierabend am Chinaturm', style: _t(22, FontWeight.w800, color: LoclColors.pureWhite, family: LoclType.display, height: 1.05)),
                ]),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _face(_faces.aylin, 28),
                  const SizedBox(width: 8),
                  Text('Aylin', style: _t(14, FontWeight.w800)),
                  Text(' hat gestartet', style: _t(14, FontWeight.w500, color: LoclColors.grey)),
                ]),
                const SizedBox(height: 10),
                Text('Englischer Garten · 12 Min. zu Fuß', style: _t(13, FontWeight.w600, color: LoclColors.grey)),
                const SizedBox(height: 12),
                Text('Dabei · 4', style: _t(15, FontWeight.w800)),
                const SizedBox(height: 8),
                Row(children: [
                  for (final (name, face) in people)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Column(children: [_face(face, 40), const SizedBox(height: 3), Text(name, style: _t(11, FontWeight.w600))]),
                    ),
                ]),
                const SizedBox(height: 12),
                Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: LoclColors.activity, borderRadius: BorderRadius.circular(999)),
                  child: Text('Bin dabei', style: _t(16, FontWeight.w800, color: LoclColors.pureWhite)),
                ),
              ]),
            ),
          ]),
        ),
      ),
      Positioned(right: 14, top: 160, child: _tag('Wer startet?', LoclColors.activity, LoclColors.pureWhite, size: 13, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8))),
      Positioned(left: 12, top: 236, child: _tag('Wer ist dabei?', const Color(0xFF111111), LoclColors.pureWhite, size: 13, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8))),
      _credit(),
    ]);
  }
}

// ---------------------------------------------------------------- 3 Connecten

class _ConnectArt extends StatelessWidget {
  const _ConnectArt();

  Widget _spot(String photo, String name) => SizedBox(
        width: 92,
        child: Column(children: [
          Container(
            decoration: BoxDecoration(border: Border.all(color: LoclColors.mint, width: 3), borderRadius: BorderRadius.circular(16)),
            child: _img(photo, 62, 62, radius: 13),
          ),
          const SizedBox(height: 4),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(11, FontWeight.w700)),
        ]),
      );

  Widget _label(String text) => Text(text, style: _t(12, FontWeight.w800, color: LoclColors.grey));

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: ColoredBox(color: LoclColors.dark ? const Color(0xFF2A1A21) : const Color(0xFFFBEFF3))),
      Positioned(
        left: 24,
        right: 24,
        top: 12,
        child: _card(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: LoclColors.sun, shape: BoxShape.circle),
                child: Text('Du', style: _t(20, FontWeight.w800, color: const Color(0xFF111111), family: LoclType.display)),
              ),
              const SizedBox(width: 10),
              _tag('5 Gemeinsamkeiten', LoclColors.mint, const Color(0xFF111111), size: 13, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
              const SizedBox(width: 10),
              ClipOval(child: Image.asset(_faces.lena, width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 168)),
            ]),
            const SizedBox(height: 8),
            Text('Du und Lena', textAlign: TextAlign.center, style: _t(20, FontWeight.w800, family: LoclType.display)),
            const SizedBox(height: 10),
            _label('EURE GEMEINSAMEN SPOTS'),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _spot(_photos.kino, 'City Kino'),
              _spot(_photos.park, 'Luitpoldpark'),
              _spot(_photos.brandhorst, 'Brandhorst'),
            ]),
            const SizedBox(height: 10),
            _label('IHR MÖGT BEIDE'),
            const SizedBox(height: 6),
            Row(children: [
              _chip('Kino', LoclColors.sky, const Color(0xFF111111)),
              const SizedBox(width: 6),
              _chip('Brunch', LoclColors.hotPink, const Color(0xFF111111)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _face(_faces.aylin, 24),
              const SizedBox(width: 8),
              Text('Ihr kennt beide Aylin', style: _t(13, FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            Container(
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(999)),
              child: Text('Connecten', style: _t(15, FontWeight.w800, color: LoclColors.pureWhite)),
            ),
          ]),
        ),
      ),
      _credit(),
    ]);
  }
}

// ---------------------------------------------------------------- 4 Dazugehören

class _CommunityArt extends StatelessWidget {
  const _CommunityArt();

  @override
  Widget build(BuildContext context) {
    final community = SizedBox(
      width: 200,
      child: _card(
        padding: EdgeInsets.zero,
        radius: 22,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              _img(_photos.kino, 200, 120),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xA6000000)]),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                bottom: 10,
                child: Text('Kultur & Kino', style: _t(20, FontWeight.w800, color: LoclColors.pureWhite, family: LoclType.display)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _faces3([_faces.sophie, _faces.max, _faces.clara], 24),
                  const SizedBox(width: 6),
                  Text('27 Mitglieder', style: _t(12, FontWeight.w700)),
                ]),
                const SizedBox(height: 10),
                Text('Ausstellungen, Kino, Lesungen. Danach reden wir drüber.', style: _t(12, FontWeight.w500, color: LoclColors.grey, height: 1.3)),
                const SizedBox(height: 10),
                Container(
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(999)),
                  child: Text('Beitreten', style: _t(13, FontWeight.w800, color: LoclColors.pureWhite)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
    final list = SizedBox(
      width: 200,
      child: _card(
        padding: EdgeInsets.zero,
        radius: 22,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              color: LoclColors.dark ? const Color(0xFF1F3A31) : const Color(0xFFDDF4EA),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Liste · 4 Spots', style: _t(11, FontWeight.w700, color: LoclColors.grey)),
                const SizedBox(height: 2),
                Text('Sonntag draußen', style: _t(20, FontWeight.w800, family: LoclType.display)),
                const SizedBox(height: 10),
                Row(children: [
                  _img(_photos.park, 86, 86, radius: 12),
                  const SizedBox(width: 6),
                  Column(children: [
                    _img(_photos.biergarten, 84, 40, radius: 10),
                    const SizedBox(height: 6),
                    _img(_photos.frauenkirche, 84, 40, radius: 10),
                  ]),
                ]),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(children: [
                _face(_faces.sophie, 26),
                const SizedBox(width: 6),
                Expanded(child: Text('Sophie · 9 mögen das', maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, FontWeight.w700))),
              ]),
            ),
          ]),
        ),
      ),
    );
    return Stack(children: [
      Positioned.fill(child: ColoredBox(color: LoclColors.dark ? const Color(0xFF16261F) : const Color(0xFFE7F6EF))),
      Positioned(left: 16, top: 34, child: Transform.rotate(angle: -0.07, child: community)),
      Positioned(right: 16, top: 70, child: Transform.rotate(angle: 0.07, child: list)),
      Positioned(left: 26, top: 340, child: _tag('Communitys', const Color(0xFF111111), LoclColors.pureWhite, size: 13, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7))),
      Positioned(right: 26, top: 352, child: _tag('Listen', LoclColors.mint, const Color(0xFF111111), size: 13, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7))),
      _credit(),
    ]);
  }
}
