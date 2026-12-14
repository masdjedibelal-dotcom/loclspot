import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';

/// Chat-Hintergrund (Belal 14.12., "wie WhatsApp, nur schöner"): ruhige
/// Fläche mit einem feinen Muster aus den dale-Stickern, leicht gedreht und
/// versetzt. So heben sich Blasen und Bilder ab, ohne dass es unruhig wird.
class ChatBackdrop extends StatelessWidget {
  const ChatBackdrop({super.key, required this.child});
  final Widget child;

  /// Grundfarbe hinter dem Muster.
  static Color get base => LoclColors.dark ? const Color(0xFF101010) : const Color(0xFFF6F1EE);

  /// Farbe der Blasen von anderen (weiß auf dem warmen Grund).
  static Color get otherBubble => LoclColors.dark ? const Color(0xFF222222) : LoclColors.pureWhite;

  @override
  Widget build(BuildContext context) {
    // ClipRect: das Muster darf nicht über den Verlauf hinaus (z. B. hinter
    // die Eingabeleiste) gezeichnet werden.
    return ClipRect(
      child: ColoredBox(
      color: base,
      child: Stack(fit: StackFit.expand, children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _StickerPattern(LoclColors.dark)),
          ),
        ),
        child,
      ]),
      ),
    );
  }
}

class _StickerPattern extends CustomPainter {
  _StickerPattern(this.dark);
  final bool dark;

  static const _cell = 74.0;
  static const _glyphs = 0x22; // DaleIcons U+E000 … U+E021

  /// Ruckeln beim Öffnen eines Chats (Belal 14.12.): Das Muster brauchte im
  /// ersten Bild rund 80 Text-Layouts. Jetzt wird es einmal pro Größe und
  /// Hell/Dunkel aufgezeichnet und danach nur noch abgespielt.
  static final Map<String, ui.Picture> _cache = {};

  @override
  void paint(Canvas canvas, Size size) {
    final cols = (size.width / _cell).ceil() + 1;
    final rows = (size.height / _cell).ceil() + 1;
    final key = '$dark:$cols:$rows';
    var pic = _cache[key];
    if (pic == null) {
      if (_cache.length > 8) _cache.clear();
      final rec = ui.PictureRecorder();
      _draw(Canvas(rec), cols, rows);
      pic = _cache[key] = rec.endRecording();
    }
    canvas.drawPicture(pic);
  }

  void _draw(Canvas canvas, int cols, int rows) {
    final color = dark ? const Color(0x14FFFFFF) : const Color(0x12000000);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        // Fester Zufall je Zelle, damit das Muster beim Neuzeichnen gleich bleibt.
        final rnd = math.Random(r * 977 + c * 131);
        final code = 0xE000 + rnd.nextInt(_glyphs);
        final tp = TextPainter(
          text: TextSpan(
            text: String.fromCharCode(code),
            style: TextStyle(fontFamily: 'DaleIcons', fontSize: 22 + rnd.nextDouble() * 8, color: color),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final x = c * _cell + (r.isOdd ? _cell / 2 : 0) + (rnd.nextDouble() - 0.5) * 18;
        final y = r * _cell + (rnd.nextDouble() - 0.5) * 18;
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate((rnd.nextDouble() - 0.5) * 0.7);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        tp.dispose();
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_StickerPattern old) => old.dark != dark;
}

/// Bild im Chat ohne Blase (wie WhatsApp): runde Ecken, Uhrzeit direkt aufs Bild.
class BareChatImage extends StatelessWidget {
  const BareChatImage({super.key, required this.url, required this.time, this.name});
  final String url;
  final String time;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width * 0.66;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (name != null)
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 3),
          child: Text(name!, style: LoclType.meta.copyWith(fontWeight: FontWeight.w800, color: LoclColors.pink)),
        ),
      GestureDetector(
        onTap: () => _open(context),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: w, minWidth: w * 0.6, maxHeight: 380, minHeight: 140),
              child: Stack(children: [
                NetImage(url, width: w, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SizedBox(width: w, height: 160, child: ColoredBox(color: LoclColors.cream))),
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x00000000), Color(0x66000000)],
                          stops: [0, 0.7, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 7,
                  child: Text(time,
                      style: LoclType.meta.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        shadows: const [Shadow(color: Color(0x99000000), blurRadius: 4)],
                      )),
                ),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }

  void _open(BuildContext context) {
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      pageBuilder: (c, _, __) => GestureDetector(
        onTap: () => Navigator.pop(c),
        onVerticalDragEnd: (_) => Navigator.pop(c),
        child: Material(
          color: Colors.black,
          child: SafeArea(
            child: Center(child: InteractiveViewer(child: NetImage(url, fit: BoxFit.contain))),
          ),
        ),
      ),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }
}
