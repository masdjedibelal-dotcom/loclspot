import 'analytics.dart';
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';
import 'home_widget_sync.dart';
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
    // Aus der Teilen-Erweiterung (Schritt 10): Inhalt kommt im Link mit.
    if (u.scheme == 'com.masdjedi.loclspots' && u.host == 'share') {
      final text = (u.queryParameters['text'] ?? '').trim();
      return {'type': 'shared', if (text.isNotEmpty) 'text': text};
    }
    final ours = u.scheme == 'dale' || (host != null && host.isNotEmpty && (u.host == host || u.host == 'www.$host'));
    if (!ours) return null;
    final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
    // dale://a/<id> hat "a" als Host.
    if (u.scheme == 'dale' && u.host.isNotEmpty) seg.insert(0, u.host);
    if (seg.length >= 2 && seg[0] == 'a') return {'type': 'meetup', 'id': seg[1]};
    if (seg.length == 1 && seg[0].startsWith('@') && seg[0].length > 1) {
      final i = u.queryParameters['i'];
      return {'type': 'username', 'name': seg[0].substring(1), if (i != null && i.isNotEmpty) 'invite': i};
    }
    if (seg.length >= 2 && seg[0] == 'u') return {'type': 'username', 'name': seg[1]};
    return null;
  }

  static Future<void> start() async {
    if (kIsWeb || _sub != null) return;
    WidgetsBinding.instance.addObserver(_Resume());
    unawaited(checkShared());
    try {
      final links = AppLinks();
      final first = await links.getInitialLink();
      if (first != null) _handle(first);
      _sub = links.uriLinkStream.listen(_handle);
    } catch (e) {
      debugPrint('ShareLinks: $e');
    }
  }

  static bool _checking = false;

  /// Liegt etwas Geteiltes bereit? Dann "Aktivität starten" damit öffnen.
  static Future<void> checkShared() async {
    if (_checking) return;
    _checking = true;
    try {
      final text = await SharedInbox.take();
      if (text != null) await PushService.open({'type': 'shared', 'text': text});
    } finally {
      _checking = false;
    }
  }

  static void _handle(Uri u) {
    final t = targetOf(u);
    if (t == null) return;
    Analytics.capture('link_opened', {'type': t['type']});
    if (t['type'] == 'shared' && t['text'] == null) {
      unawaited(checkShared());
    } else {
      PushService.open(t);
    }
  }
}

/// Beim Zurückkehren in die App nachsehen, ob etwas geteilt wurde.
class _Resume extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(ShareLinks.checkShared());
  }
}

extension SharedInbox on ShareLinks {
  /// Text/Link aus der Teilen-Erweiterung holen (nur einmal, dann gelöscht).
  static Future<String?> take() async {
    if (kIsWeb || !Platform.isIOS) return null;
    try {
      await HomeWidget.setAppGroupId(HomeWidgetSync.appGroup);
      final text = await HomeWidget.getWidgetData<String>('dale_shared');
      if (text == null || text.isEmpty) return null;
      await HomeWidget.saveWidgetData<String>('dale_shared', null);
      return text;
    } catch (_) {
      return null;
    }
  }
}
