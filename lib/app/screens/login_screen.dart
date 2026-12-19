import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../widgets/login_options.dart';
import 'story_screen.dart';

/// Einstieg: Apple, Google oder E-Mail.
///
/// Belal 18.12.: im Stil der Story davor, Ortsfoto im Vollbild, Motto
/// klein als Überzeile, das Ziel groß und weiß, helle Knöpfe.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.onDone, this.showProgress = false});
  final VoidCallback onDone;

  /// Fortschritt der Story oben (alle fünf voll), nur direkt nach der Story.
  final bool showProgress;

  /// In Widget-Tests aus (Endlos-Animationen blockieren pumpAndSettle).
  static bool animate = true;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: StoryType.night,
        body: Stack(fit: StackFit.expand, children: [
          const StoryBackdrop(photo: 'assets/story/bg/login.jpg', credit: 'Carsten Steger · CC BY-SA 4.0', creditTop: true),
          SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (showProgress)
                    Row(children: [
                      for (var i = 0; i < StoryScreen.pageCount + 1; i++) ...[
                        if (i > 0) const SizedBox(width: 5),
                        Expanded(
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(color: LoclColors.pureWhite, borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                      ],
                    ]),
                  const SizedBox(height: 16),
                  const DaleWordmark(size: 30, color: LoclColors.pureWhite, glyphColor: LoclColors.hotPink),
                ]),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 0, 26, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Semantics(
                    header: true,
                    label: 'Online finden. Offline erleben.',
                    excludeSemantics: true,
                    child: Text('ONLINE FINDEN. OFFLINE ERLEBEN.', style: StoryType.kicker),
                  ),
                  const SizedBox(height: 8),
                  // Belal 17.12. (Story): Ziel in einem Satz, groß und klar.
                  Text('Neue Leute. Neue Dinge. Gemeinsam erleben.', style: StoryType.title),
                  const SizedBox(height: 26),
                  LoginOptions(onDone: onDone, onPhoto: true),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
