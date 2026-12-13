import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import 'login_options.dart';
import 'common.dart';

/// Prüft, ob jemand angemeldet ist, und bietet sonst die Anmeldung an.
/// Überall derselbe Satz (K30), damit Anmelden nicht nach Hürde klingt.
Future<bool> ensureSignedIn(BuildContext context) async {
  final store = context.store;
  if (store.signedIn) return true;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => StoreScope(store: store, child: const _LoginSheet()),
  );
  return ok == true && store.signedIn;
}

class _LoginSheet extends StatefulWidget {
  const _LoginSheet();

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Melde dich an, um mitzumachen.', style: LoclType.heading),
          const SizedBox(height: 20),
          LoginOptions(onDone: () => Navigator.of(context).pop(true)),
        ]),
      ),
    );
  }
}
