import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/apple_sign_in.dart';
import 'common.dart';

/// Prüft, ob jemand angemeldet ist, und bietet sonst die Anmeldung an.
Future<bool> ensureSignedIn(BuildContext context, {String reason = 'Melde dich an, um mitzumachen.'}) async {
  final store = context.store;
  if (store.signedIn) return true;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => StoreScope(store: store, child: _LoginSheet(reason: reason)),
  );
  return ok == true && store.signedIn;
}

class _LoginSheet extends StatefulWidget {
  const _LoginSheet({required this.reason});
  final String reason;

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  bool _busy = false;

  Future<void> _apple() async {
    setState(() => _busy = true);
    try {
      await signInWithApple(context.store);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showLoclSnack(context, 'Anmeldung hat nicht geklappt.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Fast geschafft', style: LoclType.heading),
          const SizedBox(height: 8),
          Text(widget.reason, style: LoclType.text.copyWith(color: LoclColors.grey)),
          const SizedBox(height: 20),
          LoclButton(
            label: 'Mit Apple anmelden', icon: Icons.apple, expand: true,
            variant: LoclButtonVariant.dark,
            onPressed: _busy ? null : _apple,
          ),
        ]),
      ),
    );
  }
}
