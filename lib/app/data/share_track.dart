import 'package:share_plus/share_plus.dart';
import 'analytics.dart';

/// Teilen mit Statistik: share_opened beim Öffnen, shared wenn wirklich geteilt.
/// [what] ist ein fester Name (activity, profile, group, …), nie der Inhalt.
extension TrackedShare on SharePlus {
  Future<ShareResult> shareAs(String what, ShareParams params) async {
    Analytics.capture('share_opened', {'what': what});
    final r = await share(params);
    if (r.status == ShareResultStatus.success) {
      // raw = Ziel-App laut iOS (z. B. com.apple.UIKit.activity.Message), ohne Inhalt.
      Analytics.capture('shared', {'what': what, 'target': r.raw.isEmpty ? null : r.raw});
    }
    return r;
  }
}
