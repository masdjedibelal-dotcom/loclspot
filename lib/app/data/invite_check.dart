import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_design.dart';
import '../widgets/cards.dart' show personAvatarOf;
import '../widgets/common.dart';

/// Eingeladen werden (Belal 14.12.: "Direkt befreundet nach 1 Tipp").
/// Der Code kommt entweder über den Link (/@name?i=CODE, App schon da) oder
/// über die Zwischenablage: Die Einladungsseite kopiert "dale-invite:CODE",
/// bevor sie zum App Store geht. Nach der Anmeldung fragt dale einmal nach.
class InviteCheck {
  InviteCheck._();
  static String? pendingCode;
  static const _key = 'invite_clipboard_checked';
  static final _re = RegExp(r'dale-invite:([a-z0-9]{6,20})');

  /// Einmal nach dem Onboarding (Zwischenablage) bzw. nach einem Link.
  static Future<void> run(BuildContext context) async {
    var code = pendingCode;
    pendingCode = null;
    if (code == null) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_key) == true) return;
      await prefs.setBool(_key, true);
      try {
        // Nur wenn wirklich Text da ist, fragt iOS "Einfügen erlauben?".
        if (!await Clipboard.hasStrings()) return;
        final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
        code = _re.firstMatch(t)?.group(1);
      } catch (_) {
        return;
      }
    }
    if (code == null || !context.mounted) return;
    final store = context.store;
    if (!store.signedIn) {
      pendingCode = code;
      return;
    }
    final inviter = await store.api.inviteInfo(code).catchError((_) => null);
    if (inviter == null || store.following.contains(inviter.id) || !context.mounted) return;
    final yes = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: LoclColors.card,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            personAvatarOf(inviter, size: 72),
            const SizedBox(height: 12),
            Text('${inviter.firstName} hat dich eingeladen', style: LoclType.heading, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text('Gebt euch ein 🙌 High Five, dann seid ihr verbunden, seht, was ihr vorhabt, und könnt euch direkt verabreden.',
                textAlign: TextAlign.center, style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 18),
            LoclButton(label: '🙌 High Five zurück', expand: true, onPressed: () => Navigator.pop(c, true)),
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Später', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
          ]),
        ),
      ),
    );
    if (yes != true) return;
    try {
      await store.api.acceptInvite(code);
      HapticFeedback.mediumImpact();
      await store.refreshFollowing();
    } catch (e) {
      if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }
}
