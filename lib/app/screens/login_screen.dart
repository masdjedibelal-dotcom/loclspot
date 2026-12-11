import 'package:flutter/material.dart';
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../../services/auth_service.dart';
import '../widgets/common.dart';

/// Einstieg: Apple, Google oder erst mal umschauen.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;

  Future<void> _signIn(Future<void> Function() method) async {
    setState(() => _busy = true);
    try {
      await method();
      if (mounted) widget.onDone();
    } catch (e) {
      if (mounted) showLoclSnack(context, 'Anmeldung hat nicht geklappt. Versuch es nochmal.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Column(children: [
          const Expanded(child: _StickerCloud()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('locl', style: LoclType.heading.copyWith(color: LoclColors.pink, fontSize: 22)),
              const SizedBox(height: 10),
              const Text('Raus aus dem Feed. Rein in deine Stadt.', style: LoclType.hero),
              const SizedBox(height: 12),
              Text('Entdecke Orte, die deine Freunde lieben, und triff Leute, die dasselbe mögen.',
                  style: LoclType.text.copyWith(color: LoclColors.grey)),
              const SizedBox(height: 20),
              LoclButton(
                label: 'Mit Apple fortfahren', icon: Icons.apple, expand: true,
                variant: LoclButtonVariant.dark,
                onPressed: _busy ? null : () => _signIn(auth.signInWithApple),
              ),
              if (AppConfig.googleIosClientId.isNotEmpty) ...[
              const SizedBox(height: 10),
              LoclButton(
                label: 'Mit Google fortfahren', expand: true, variant: LoclButtonVariant.soft,
                onPressed: _busy ? null : () => _signIn(auth.signInWithGoogle),
              ),
              ],
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: _busy ? null : widget.onDone,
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
                    boxShadow: const [BoxShadow(color: Color(0x241B1230), blurRadius: 28, offset: Offset(0, 12))],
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
