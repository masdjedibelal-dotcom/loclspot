import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import '../../config/app_config.dart';
import 'push.dart';

/// Teilen-Links (Schritt 9): {legalBaseUrl}/a/{id} öffnet die Aktivität,
/// {legalBaseUrl}/@name das Profil. Funktioniert als Universal Link, sobald
/// die Domain steht (Entitlement applinks:<Domain> setzt der CI-Lauf über
/// die Repo-Variable APP_LINK_DOMAIN). Ohne Domain bleibt alles still.
class ShareLinks {
  ShareLinks._();
  static StreamSubscription<Uri>? _sub;

  /// Ziel zu einem Link, oder null, wenn er nicht zu dale gehört.
  static Map<String, String>? targetOf(Uri u, {String base = AppConfig.legalBaseUrl}) {
    final host = Uri.tryParse(base)?.host;
    final ours = u.scheme == 'dale' || (host != null && host.isNotEmpty && (u.host == host || u.host == 'www.$host'));
    if (!ours) return null;
    final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
    // dale://a/<id> hat "a" als Host.
    if (u.scheme == 'dale' && u.host.isNotEmpty) seg.insert(0, u.host);
    if (seg.length >= 2 && seg[0] == 'a') return {'type': 'meetup', 'id': seg[1]};
    if (seg.length == 1 && seg[0].startsWith('@') && seg[0].length > 1) return {'type': 'username', 'name': seg[0].substring(1)};
    if (seg.length >= 2 && seg[0] == 'u') return {'type': 'username', 'name': seg[1]};
    return null;
  }

  static Future<void> start() async {
    if (kIsWeb || _sub != null) return;
    try {
      final links = AppLinks();
      final first = await links.getInitialLink();
      if (first != null) _handle(first);
      _sub = links.uriLinkStream.listen(_handle);
    } catch (e) {
      debugPrint('ShareLinks: $e');
    }
  }

  static void _handle(Uri u) {
    final t = targetOf(u);
    if (t != null) PushService.open(t);
  }
}
