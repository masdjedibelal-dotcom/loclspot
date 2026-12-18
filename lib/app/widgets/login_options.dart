import '../../design/widgets/google_g.dart';
import 'package:flutter/material.dart';
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../data/apple_sign_in.dart';
import '../data/google_sign_in.dart';
import 'common.dart';
import 'legal_links.dart';

/// Anmelde-Knöpfe: Apple, Google (wenn eingerichtet) und E-Mail-Code.
class LoginOptions extends StatefulWidget {
  const LoginOptions({super.key, required this.onDone, this.onPhoto = false});
  final VoidCallback onDone;

  /// Helle Knöpfe auf dunklem Foto (Story-Login).
  final bool onPhoto;

  @override
  State<LoginOptions> createState() => _LoginOptionsState();
}

class _LoginOptionsState extends State<LoginOptions> {
  bool _busy = false;

  Future<void> _run(Future<bool> Function() method) async {
    setState(() => _busy = true);
    try {
      if (await method() && mounted) widget.onDone();
    } catch (_) {
      if (mounted)
        showLoclSnack(
            context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LoclButton(
            label: 'Mit Apple fortfahren',
            icon: Icons.apple,
            expand: true,
            variant: widget.onPhoto ? LoclButtonVariant.light : LoclButtonVariant.dark,
            onPressed: _busy
                ? null
                : () => _run(() async {
                      await signInWithApple(store);
                      return true;
                    }),
          ),
          if (googleSignInAvailable) ...[
            const SizedBox(height: 10),
            LoclButton(
              label: 'Mit Google fortfahren',
              leading: const GoogleG(size: 20),
              expand: true,
              variant: widget.onPhoto ? LoclButtonVariant.glass : LoclButtonVariant.soft,
              onPressed:
                  _busy ? null : () => _run(() => signInWithGoogle(store)),
            ),
          ],
          if (AppConfig.emailCodeLogin) ...[
            const SizedBox(height: 10),
            LoclButton(
              label: 'Mit E-Mail-Code',
              icon: DaleIcons.chat,
              expand: true,
              variant: widget.onPhoto ? LoclButtonVariant.glass : LoclButtonVariant.soft,
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        final ok = await showModalBottomSheet<bool>(
                          context: context,
                          isScrollControlled: true,
                          showDragHandle: true,
                          backgroundColor: LoclColors.white,
                          builder: (_) => StoreScope(
                              store: store, child: const _EmailCodeSheet()),
                        );
                        return ok == true;
                      }),
            ),
          ],
          const SizedBox(height: 12),
          LegalConsentNote(color: widget.onPhoto ? const Color(0x99FFFFFF) : null),
        ]);
  }
}

class _EmailCodeSheet extends StatefulWidget {
  const _EmailCodeSheet();
  @override
  State<_EmailCodeSheet> createState() => _EmailCodeSheetState();
}

class _EmailCodeSheetState extends State<_EmailCodeSheet> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  bool get _review => _email.text.trim().toLowerCase() == 'review@daleapp.de';

  bool get _validEmail =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());

  Future<void> _send() async {
    if (!_validEmail) {
      setState(() => _error = 'Bitte gib eine gültige E-Mail-Adresse ein.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.store.api.sendEmailCode(_email.text.trim());
      if (mounted) setState(() => _sent = true);
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Code senden hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length < 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final store = context.store;
    try {
      await store.api.verifyEmailCode(_email.text.trim(), code);
      await store.signedInChanged();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Der Code stimmt nicht oder ist abgelaufen.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_sent ? 'Code eingeben' : 'Mit E-Mail anmelden',
                style: LoclType.heading),
            const SizedBox(height: 6),
            Text(
                _sent
                    ? 'Wir haben dir einen 6-stelligen Code an ${_email.text.trim()} geschickt.'
                    : 'Wir schicken dir einen Code, kein Passwort nötig.',
                style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 14),
            if (!_sent)
              TextField(
                controller: _email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: loclInput('E-Mail-Adresse'),
              )
            else
              TextField(
                controller: _code,
                autofocus: true,
                // Prüf-Zugang (App-Store-Prüfung): fester Code mit Buchstaben
                // und mehr als 6 Zeichen, darum dort freie Eingabe.
                keyboardType: _review ? TextInputType.visiblePassword : TextInputType.number,
                maxLength: _review ? 40 : 6,
                autofillHints: _review ? null : const [AutofillHints.oneTimeCode],
                onChanged: (v) {
                  if (!_review && v.trim().length == 6) _verify();
                },
                decoration: loclInput('Code').copyWith(counterText: ''),
              ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!,
                  style: LoclType.meta.copyWith(color: LoclColors.pink)),
            ],
            const SizedBox(height: 14),
            LoclButton(
              label: _sent ? 'Anmelden' : 'Code senden',
              expand: true,
              onPressed: _busy ? null : (_sent ? _verify : _send),
            ),
            if (_sent)
              Center(
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _sent = false;
                            _code.clear();
                          }),
                  child: Text('Andere E-Mail oder neuen Code',
                      style:
                          LoclType.textStrong.copyWith(color: LoclColors.grey)),
                ),
              ),
          ]),
    );
  }
}
