import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import 'auth_gate.dart';
import 'common.dart';

/// Gründe zum Melden. Ab drei Meldungen von verschiedenen Leuten wird ein Inhalt
/// automatisch ausgeblendet, bis ihn jemand geprüft hat.
const reportReasons = [
  'Belästigung oder Mobbing',
  'Nacktheit oder sexuelle Inhalte',
  'Gewalt oder Drohung',
  'Hass oder Diskriminierung',
  'Spam oder Betrug',
  'Person ist unter 18',
  'Etwas anderes',
];

/// Fragt nach dem Grund und meldet den Inhalt. [type] wie in der Tabelle reports:
/// moment, profile, group, group_message, direct_message, meetup, question, answer.
Future<void> reportContent(BuildContext context, {required String type, required String id, String what = 'Inhalt'}) async {
  final store = context.store;
  final reason = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('$what melden', style: LoclType.heading),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Die Person erfährt nicht, wer sie gemeldet hat. Bei Gefahr ruf bitte die 110.',
              style: LoclType.meta.copyWith(fontSize: 14)),
        ),
        for (final r in reportReasons) ListTile(title: Text(r), onTap: () => Navigator.pop(c, r)),
      ]),
    ),
  );
  if (reason == null || !context.mounted) return;
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um Inhalte zu melden.')) return;
  try {
    await store.api.report(type, id, reason);
    if (context.mounted) showLoclSnack(context, 'Danke, wir schauen uns das an.');
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
  }
}

/// Blockieren mit kurzer Rückfrage.
Future<bool> blockPerson(BuildContext context, {required String id, required String name}) async {
  final store = context.store;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('$name blockieren?'),
      content: Text('$name kann dir nicht mehr schreiben, und ihr seht keine Momente und Treffen mehr voneinander.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Blockieren')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  if (!await ensureSignedIn(context)) return false;
  try {
    await store.api.block(id);
    await store.refreshNearby();
    if (context.mounted) showLoclSnack(context, '$name ist blockiert.');
    return true;
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    return false;
  }
}
