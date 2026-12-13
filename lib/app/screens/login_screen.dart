import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../widgets/login_options.dart';

/// Einstieg: Apple, Google oder erst mal umschauen.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Column(children: [
          const Expanded(child: _StickerCloud()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [DaleGlyph(size: 34), SizedBox(width: 6), DaleWordmark(size: 26)]),
              const SizedBox(height: 10),
              Text('Sieh, was jetzt um dich los ist. Und geh hin.', style: LoclType.hero),
              const SizedBox(height: 12),
              Text('Hier posten nur Leute, die gerade vor Ort sind. Keine Werbung.',
                  style: LoclType.text.copyWith(color: LoclColors.grey)),
              const SizedBox(height: 20),
              LoginOptions(onDone: widget.onDone),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Echte Fotos von Münchner Orten (Wikimedia Commons, freie Lizenzen), live
/// geladen. Belal 13.12.: oben Bilder von Spots statt Buchstaben.
const _wm = 'https://thumb.wikimedia.org/wikipedia/commons/thumb';
const _photos = [
  '$_wm/9/96/Cafe_Jasmin_2%2C_Steinheilstr._20%2C_Munich.JPG/1280px-Cafe_Jasmin_2%2C_Steinheilstr._20%2C_Munich.JPG',
  '$_wm/1/1a/Dachterrasse_von_Hotel_Deutsche_Eiche.jpg/1280px-Dachterrasse_von_Hotel_Deutsche_Eiche.jpg',
  '$_wm/e/ef/Viktualienmarkt_2016.jpg/1280px-Viktualienmarkt_2016.jpg',
  '$_wm/5/55/Surfer_auf_und_an_der_Eisbachwelle_M%C3%BCnchen_Bild_1_2023-11-04.jpg/1280px-Surfer_auf_und_an_der_Eisbachwelle_M%C3%BCnchen_Bild_1_2023-11-04.jpg',
  '$_wm/2/25/Irish_Pub_Kennedys_Sendlinger-Tor-Platz_11_M%C3%BCnchen_2024-12-17.jpg/1280px-Irish_Pub_Kennedys_Sendlinger-Tor-Platz_11_M%C3%BCnchen_2024-12-17.jpg',
  '$_wm/3/35/Maximilianeum_mit_Br%C3%BCckenstatue_-_M%C3%BCnchen.JPG/1280px-Maximilianeum_mit_Br%C3%BCckenstatue_-_M%C3%BCnchen.JPG',
];

/// Rundes Foto mit dale-Verlauf als Ring (wie eine Story).
class _PhotoBubble extends StatelessWidget {
  const _PhotoBubble(this.url, {this.size = 56, this.color = const Color(0xFFFFD6E4)});
  final String url;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LoclColors.gradient,
            boxShadow: [BoxShadow(color: Color(0x24111111), blurRadius: 18, offset: Offset(0, 8))]),
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          child: ClipOval(
            child: Container(
              width: size,
              height: size,
              color: color,
              child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
        ),
      );
}

class _StickerCloud extends StatelessWidget {
  const _StickerCloud();

  @override
  Widget build(BuildContext context) {
    // Wort, Farbe, Drehung, x, y, Foto
    const stickers = [
      ('Kaffee', LoclColors.sun, -0.12, 0.04, 0.07, 0),
      ('Rooftop', LoclColors.violet, 0.09, 0.46, 0.02, 1),
      ('Flohmarkt', LoclColors.mint, 0.06, 0.06, 0.38, 2),
      ('Surfen', LoclColors.sky, -0.09, 0.5, 0.33, 3),
      ('Drinks', LoclColors.hotPink, -0.05, 0.24, 0.66, 4),
    ];
    return LayoutBuilder(builder: (context, c) {
      return ExcludeSemantics(
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          for (final (word, color, angle, x, y, photo) in stickers)
            Positioned(
              left: x * c.maxWidth,
              top: y * c.maxHeight,
              child: Transform.rotate(
                angle: angle,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(7, 7, 20, 7),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: const [BoxShadow(color: Color(0x24111111), blurRadius: 28, offset: Offset(0, 12))],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    ClipOval(
                      child: Container(
                        width: 48,
                        height: 48,
                        color: Colors.white.withValues(alpha: 0.4),
                        child: Image.network(_photos[photo], fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(word, style: LoclType.heading.copyWith(fontSize: 24, color: LoclColors.onColor(color))),
                  ]),
                ),
              ),
            ),
          Positioned(left: c.maxWidth * 0.76, top: c.maxHeight * 0.2, child: _PhotoBubble(_photos[5], size: 46)),
          Positioned(left: c.maxWidth * 0.78, top: c.maxHeight * 0.62, child: _PhotoBubble(_photos[0], size: 40, color: LoclColors.butter)),
          Positioned(
            right: 8,
            bottom: 0,
            child: Text('Fotos: Wikimedia Commons', style: LoclType.meta.copyWith(fontSize: 10, color: LoclColors.grey.withValues(alpha: 0.7))),
          ),
        ]),
      );
    });
  }
}
