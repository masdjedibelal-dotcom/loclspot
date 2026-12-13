import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../screens/settings_screen.dart' show changeAvatar, editProfile;
import 'common.dart';

/// Vertrauen vor dem Treffen: Wer eine Aktivität startet oder mitmacht,
/// braucht ein Profilfoto und Interessen. So sehen andere, mit wem sie
/// sich treffen.
Future<bool> ensureTrustProfile(BuildContext context) async {
  final store = context.store;
  bool photo() => (store.me?.avatarUrl ?? '').trim().isNotEmpty;
  bool interests() => store.myInterests.isNotEmpty;
  if (photo() && interests()) return true;
  await showGlassSheet<void>(
    context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Kurz dein Profil fertig machen', style: LoclType.title),
            const SizedBox(height: 6),
            Text('Wer sich mit anderen trifft, zeigt ein echtes Foto und was ihn interessiert. Das schafft Vertrauen auf beiden Seiten.',
                style: LoclType.text),
            const SizedBox(height: 14),
            _Step(
              done: photo(),
              icon: Icons.account_circle_outlined,
              label: 'Profilfoto',
              onTap: () async {
                await changeAvatar(c);
                setState(() {});
              },
            ),
            _Step(
              done: interests(),
              icon: Icons.interests_outlined,
              label: 'Interessen',
              onTap: () async {
                await editProfile(c);
                setState(() {});
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: LoclButton(
                label: photo() && interests() ? 'Weiter' : 'Später',
                onPressed: () => Navigator.pop(c),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
  return photo() && interests();
}

class _Step extends StatelessWidget {
  const _Step({required this.done, required this.icon, required this.label, required this.onTap});
  final bool done;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(done ? Icons.check_circle : icon, color: done ? LoclColors.mint : null),
        title: Text(label, style: LoclType.textStrong),
        trailing: done ? null : const Icon(Icons.chevron_right),
        onTap: done ? null : onTap,
      );
}
