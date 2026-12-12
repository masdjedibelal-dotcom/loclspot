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
              Text('Momente gibt es hier nur von Leuten, die gerade vor Ort sind. Keine Werbung, keine Influencer.',
                  style: LoclType.text.copyWith(color: LoclColors.grey)),
              const SizedBox(height: 20),
              LoginOptions(onDone: widget.onDone),
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: widget.onDone,
                  child: Text('Erst mal umschauen', style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _StickerCloud extends StatelessWidget {
  const _StickerCloud();

  @override
  Widget build(BuildContext context) {
    const stickers = [
      ('Kaffee', LoclColors.sun, -0.14, 0.06, 0.08),
      ('Rooftop', LoclColors.violet, 0.1, 0.52, 0.02),
      ('Flohmarkt', LoclColors.mint, 0.07, 0.08, 0.38),
      ('Laufen', LoclColors.sky, -0.1, 0.56, 0.34),
      ('Brunch', LoclColors.hotPink, -0.05, 0.28, 0.66),
    ];
    return LayoutBuilder(builder: (context, c) {
      return ExcludeSemantics(
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          for (final (word, color, angle, x, y) in stickers)
            Positioned(
              left: x * c.maxWidth,
              top: y * c.maxHeight,
              child: Transform.rotate(
                angle: angle,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: const [BoxShadow(color: Color(0x24111111), blurRadius: 28, offset: Offset(0, 12))],
                  ),
                  child: Text(word, style: LoclType.heading.copyWith(fontSize: 28, color: LoclColors.onColor(color))),
                ),
              ),
            ),
          Positioned(left: c.maxWidth * 0.74, top: c.maxHeight * 0.24,
              child: const LoclAvatar(initials: 'L', background: LoclColors.blush, size: 44, storyRing: true)),
          Positioned(left: c.maxWidth * 0.07, top: c.maxHeight * 0.6,
              child: const LoclAvatar(initials: 'T', background: LoclColors.ice, size: 40, storyRing: true)),
        ]),
      );
    });
  }
}
