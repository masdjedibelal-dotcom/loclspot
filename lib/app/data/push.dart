import 'invite_check.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../routes.dart';
import '../screens/meetup_chat_screen.dart';
import '../screens/shell_screen.dart';
import '../widgets/meetup_card.dart';
import 'locl_store.dart';

/// Push-Mitteilungen (iOS, APNs) über den nativen Kanal "dale/push".
/// Das Gerät meldet seinen Token, der mit grober Lage (ca. 1 km) in
/// push_devices landet. Versand macht die Edge Function push-dispatch.
class PushService {
  PushService._();
  static const _ch = MethodChannel('dale/push');
  static LoclStore? _store;
  static BuildContext Function()? _context;
  static String? token;
  static bool _asked = false;

  /// Einmal pro Start nach der Anmeldung: fragt (nur beim ersten Mal sichtbar)
  /// nach Erlaubnis und meldet den Token.
  static Future<void> start(LoclStore store, BuildContext Function() context) async {
    if (kIsWeb || !Platform.isIOS || _asked || !store.signedIn) return;
    _asked = true;
    _store = store;
    _context = context;
    WidgetsBinding.instance.addObserver(_BadgeOnResume());
    _ch.setMethodCallHandler(_onCall);
    try {
      // K17: nicht beim Start fragen. Noch nie gefragt? Dann erst nach dem
      // ersten "Bin dabei" (askAfterJoin), mit Grund ("Wir sagen dir, wer kommt").
      final st = await _ch.invokeMethod<String>('status');
      if (st != 'notDetermined') await _ch.invokeMethod('register');
      final pending = await _ch.invokeMethod<Map>('pendingOpen');
      if (pending != null) _open(Map<String, String>.from(pending.map((k, v) => MapEntry('$k', '$v'))));
    } catch (e) {
      debugPrint('Push: $e');
    }
  }

  static Future<dynamic> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'token':
        token = call.arguments as String?;
        await touch();
      case 'received':
        unawaited(_store?.loadBadge());
      case 'open':
        unawaited(_store?.loadBadge());
        final m = call.arguments as Map?;
        if (m != null) _open(Map<String, String>.from(m.map((k, v) => MapEntry('$k', '$v'))));
    }
  }

  /// Erlaubnis jetzt erfragen (Onboarding). true = erlaubt.
  static Future<bool> requestNow() async {
    if (kIsWeb || !Platform.isIOS) return false;
    _ch.setMethodCallHandler(_onCall);
    try {
      return await _ch.invokeMethod<bool>('register') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Nur für den Simulator-Rundgang: keine System-Abfrage, die Bilder verdeckt.
  static bool skipPrompt = false;

  /// Nach der ersten Zusage einmal nach Mitteilungen fragen (K17).
  static Future<void> askAfterJoin() async {
    if (skipPrompt) return;
    if (await status() == 'notDetermined') await requestNow();
  }

  /// "notDetermined", "denied" oder "authorized" (null außerhalb von iOS).
  static Future<String?> status() async {
    if (kIsWeb || !Platform.isIOS) return null;
    try {
      return await _ch.invokeMethod<String>('status');
    } catch (_) {
      return null;
    }
  }

  static Future<void> openSettings() async {
    try {
      await _ch.invokeMethod('openSettings');
    } catch (_) {}
  }

  /// Zahl am App-Icon (ungelesene Chats + offene Anfragen).
  static Future<void> setBadge(int n) async {
    if (kIsWeb || !Platform.isIOS) return;
    try {
      await _ch.invokeMethod('setBadge', n);
    } catch (_) {}
  }

  /// Token + grobe Lage speichern (bei jedem Laden der Umgebung).
  static Future<void> touch() async {
    final s = _store, t = token;
    if (s == null || t == null || !s.signedIn) return;
    try {
      await s.api.savePushDevice(t, s.lat, s.lng);
    } catch (e) {
      debugPrint('Push: Token speichern: $e');
    }
  }

  /// Tipp auf eine Mitteilung oder einen Teilen-Link: passendes Ziel öffnen.
  static Future<void> open(Map<String, String> data) => _open(data);

  static Future<void> _open(Map<String, String> data) async {
    final store = _store, ctx = _context?.call();
    if (store == null || ctx == null || !ctx.mounted) return;
    switch (data['type']) {
      case 'dm':
        final p = await store.api.profile(data['person'] ?? '');
        if (p != null && ctx.mounted) LoclRoutes.dm(ctx, p);
      case 'person':
        final p = await store.api.profile(data['id'] ?? '');
        if (p != null && ctx.mounted) LoclRoutes.person(ctx, p);
      case 'spot':
        final id = data['id'] ?? '';
        final s = store.spot(id) ?? (await store.fetchSpots([id])).firstOrNull;
        if (s != null && ctx.mounted) LoclRoutes.spot(ctx, s);
      case 'meetup' || 'meetup_chat' || 'meetup_after':
        await store.loadMeetups();
        final m = [...store.meetups, ...store.allMeetups, ...store.gesuche].where((m) => m.id == data['id']).firstOrNull;
        if (m == null || !ctx.mounted) return;
        if (data['type'] == 'meetup_chat') {
          unawaited(MeetupChatScreen.open(ctx, m));
        } else if (data['type'] == 'meetup_after') {
          unawaited(showMeetupAfter(ctx, m));
        } else {
          unawaited(showMeetup(ctx, m));
        }
      case 'username':
        if ((data['invite'] ?? '').isNotEmpty) {
          InviteCheck.pendingCode = data['invite'];
          if (ctx.mounted) await InviteCheck.run(ctx);
          return;
        }
        final name = (data['name'] ?? '').toLowerCase();
        final hits = await store.api.searchPeople(name);
        final p = hits.where((p) => p.username?.toLowerCase() == name).firstOrNull;
        if (p != null && ctx.mounted) LoclRoutes.person(ctx, p);
      case 'shared':
        // Geteilter Link (TikTok, Instagram, Maps …): daraus eine Aktivität machen.
        final text = data['text'] ?? '';
        if (text.isNotEmpty && ctx.mounted) unawaited(startMeetup(ctx, null, note: sharedNote(text)));
      case 'list':
        // Neue Orte in einer gespeicherten Liste (push-dispatch, list_update).
        final l = await store.api.list(data['id'] ?? '');
        if (l != null && ctx.mounted) LoclRoutes.list(ctx, l);
      case 'weekend':
        if (ctx.mounted) ShellScreen.goTo(ctx, ShellTab.home);
    }
  }
}


/// Beim Zurückkehren in die App die Zahl am Icon neu holen.
class _BadgeOnResume extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(PushService._store?.loadBadge());
  }
}
