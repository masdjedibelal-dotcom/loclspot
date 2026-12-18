import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/app_config.dart';
import '../../design/locl_design.dart';

/// Rechtliche Seiten. Die Texte liegen auf der Website, die App verlinkt nur.
enum LegalPage {
  privacy('Datenschutzerklärung', 'datenschutz'),
  imprint('Impressum', 'impressum'),
  terms('Nutzungsbedingungen', 'nutzungsbedingungen'),
  community('Community-Regeln', 'community-regeln'),
  credits('Quellen & Bildnachweise', 'bildnachweise');

  const LegalPage(this.title, this.path);
  final String title;
  final String path;

  Uri get uri => Uri.parse('${AppConfig.legalBaseUrl}/$path');
  Future<void> open() => launchUrl(uri, mode: LaunchMode.inAppBrowserView);
}

/// Hinweis unter den Anmelde-Knöpfen: Zustimmung, 18+, Links.
class LegalConsentNote extends StatefulWidget {
  const LegalConsentNote({super.key, this.color});

  /// Schriftfarbe, z. B. hell auf dem Story-Foto.
  final Color? color;
  @override
  State<LegalConsentNote> createState() => _LegalConsentNoteState();
}

class _LegalConsentNoteState extends State<LegalConsentNote> {
  final _taps = <TapGestureRecognizer>[];

  TextSpan _link(LegalPage p) {
    final r = TapGestureRecognizer()..onTap = p.open;
    _taps.add(r);
    return TextSpan(text: p.title, recognizer: r, style: const TextStyle(decoration: TextDecoration.underline));
  }

  @override
  void dispose() {
    for (final r in _taps) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _taps) {
      r.dispose();
    }
    _taps.clear();
    return Text.rich(
      TextSpan(style: LoclType.meta.copyWith(fontSize: 12, color: widget.color), children: [
        // Kurz (Belal 14.12.): eine Zeile. Community-Regeln sind in den
        // Nutzungsbedingungen verlinkt.
        const TextSpan(text: 'Ab 18 · '),
        _link(LegalPage.terms),
        const TextSpan(text: ' · '),
        _link(LegalPage.privacy),
      ]),
      textAlign: TextAlign.center,
    );
  }
}
