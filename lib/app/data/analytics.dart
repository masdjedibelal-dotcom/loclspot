import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Nutzungsstatistik und Fehlerberichte über PostHog (EU-Cloud, Frankfurt).
///
/// Bewusst schlank und ohne natives SDK:
/// - keine Werbe-ID (IDFA), kein App-Tracking-Transparency-Dialog, kein
///   Cross-App-Tracking, keine Bildschirmaufnahmen, kein Autocapture;
/// - nichts wird dauerhaft auf dem Gerät gespeichert außer dem Schalter
///   "Nutzungsstatistik" aus den Einstellungen. Vor dem Login gibt es nur
///   eine flüchtige Sitzungs-ID, danach die Konto-ID aus Supabase;
/// - keine Inhalte (Texte, Fotos, Orte, Koordinaten), nur was passiert ist;
/// - IP wird nicht zur Ortung genutzt ($geoip_disable).
///
/// Event-Namen sind mit dem Admin-Dashboard abgestimmt, siehe
/// docs/tracking.md. Neue Events dort eintragen.
class Analytics {
  Analytics._();

  /// Öffentlicher Projekt-Schlüssel (nur Schreiben, darf in Apps stehen).
  static const String projectKey = String.fromEnvironment(
    'POSTHOG_KEY',
    defaultValue: 'phc_yXJh4swTu2c9fGs2qqvk37nqAdqj7Vyd883LMWEdHkYm',
  );
  static const String host = String.fromEnvironment('POSTHOG_HOST', defaultValue: 'https://eu.i.posthog.com');

  /// Build-Nummer aus der CI (github.run_number).
  static const String appBuild = String.fromEnvironment('APP_BUILD');
  static const String appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0');

  /// Im Debug-Modus nur mit --dart-define=POSTHOG_DEBUG=true senden.
  static const bool _sendInDebug = bool.fromEnvironment('POSTHOG_DEBUG');

  static const prefKey = 'dale_analytics_on';
  static const _maxQueue = 300;
  static const _flushEvery = Duration(seconds: 30);
  static const _flushAt = 20;
  static const _maxExceptionsPerRun = 25;

  /// Einstellung "Nutzungsstatistik teilen" (Standard an, jederzeit abschaltbar).
  static final ValueNotifier<bool> enabled = ValueNotifier(true);

  static bool _ready = false;
  static String _anonId = _uuid();
  static String? _userId;
  static final List<Map<String, dynamic>> _queue = [];
  static Timer? _timer;
  static bool _sending = false;
  static int _exceptions = 0;
  static final Set<String> _seenErrors = {};
  static String? _lastScreen;

  @visibleForTesting
  static http.Client? client;
  static http.Client? _http;
  @visibleForTesting
  static List<Map<String, dynamic>> get queued => List.unmodifiable(_queue);

  static bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Senden überhaupt möglich (Schlüssel da, kein Test, Release oder Debug-Schalter).
  static bool get _canSend => projectKey.isNotEmpty && !_inTest && (kReleaseMode || _sendInDebug);

  /// Einmal beim Start, vor runApp.
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(prefKey) ?? true;
    } catch (_) {}
    _ready = true;
    _installErrorHandlers();
    WidgetsBinding.instance.addObserver(_Lifecycle());
    _timer ??= Timer.periodic(_flushEvery, (_) => flush());
  }

  /// Schalter in den Einstellungen.
  static Future<void> setEnabled(bool on) async {
    if (!on) capture('analytics_disabled');
    if (!on) await flush();
    enabled.value = on;
    if (!on) _queue.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefKey, on);
    } catch (_) {}
    if (on) capture('analytics_enabled');
  }

  /// Nach Login/Logout (Supabase-Auth). Verknüpft die Sitzungs-ID mit dem Konto.
  static void identify(String? userId) {
    if (userId == _userId) return;
    if (userId == null) {
      _userId = null;
      _anonId = _uuid();
      return;
    }
    final anon = _anonId;
    _userId = userId;
    _enqueue('\$identify', {'\$anon_distinct_id': anon});
  }

  static String get _distinctId => _userId ?? _anonId;

  /// Ein Ereignis. Eigenschaften nur aus festen Werten (keine Inhalte).
  static void capture(String event, [Map<String, Object?> props = const {}]) {
    if (!enabled.value) return;
    _enqueue(event, {for (final e in props.entries) if (e.value != null) e.key: e.value});
  }

  /// Zuletzt aufgerufene Seite (für den Ruckel-Messer).
  static String? get currentScreen => _lastScreen;

  /// Nach "Zurück" wieder die Seite darunter als aktuell merken (ohne Event).
  static void restoreScreen(String? name) => _lastScreen = name;

  /// Seitenaufruf, z. B. "spot", "tab_home".
  static void screen(String name) {
    if (name == _lastScreen) return;
    _lastScreen = name;
    // Name mit dem Admin-Dashboard abgestimmt (screen_viewed, properties.screen).
    capture('screen_viewed', {'screen': name});
  }

  /// Fehler und Abstürze für PostHog Error Tracking.
  static void exception(Object error, StackTrace? stack, {bool handled = false, String? where}) {
    if (!enabled.value || _exceptions >= _maxExceptionsPerRun) return;
    final type = error.runtimeType.toString();
    final value = _short(error.toString(), 400);
    final key = '$type|$value';
    if (!_seenErrors.add(key)) return;
    _exceptions++;
    _enqueue('\$exception', {
      '\$exception_level': handled ? 'error' : 'fatal',
      if (where != null) 'where': where,
      '\$exception_list': [
        {
          'type': type,
          'value': value,
          'mechanism': {'handled': handled, 'synthetic': false, 'type': where ?? 'generic'},
          if (stack != null) 'stacktrace': {'type': 'raw', 'frames': _frames(stack)},
        }
      ],
    });
    if (!handled) unawaited(flush());
  }

  static void _enqueue(String event, Map<String, Object?> props) {
    if (!_ready && !_inTest) return;
    if (_queue.length >= _maxQueue) _queue.removeAt(0);
    _queue.add({
      'event': event,
      'distinct_id': _distinctId,
      'uuid': _uuid(),
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'properties': {
        ...props,
        '\$lib': 'dale-flutter',
        '\$os': kIsWeb ? 'web' : Platform.operatingSystem,
        if (!kIsWeb) '\$os_version': _short(Platform.operatingSystemVersion, 60),
        if (appBuild.isNotEmpty) '\$app_build': appBuild,
        '\$app_version': appVersion,
        '\$geoip_disable': true,
        if (_userId == null) '\$process_person_profile': false,
      },
    });
    if (_queue.length >= _flushAt) unawaited(flush());
  }

  /// Schickt die Warteschlange. Bei Fehlern bleibt sie für den nächsten Versuch.
  static Future<void> flush() async {
    if (_sending || _queue.isEmpty) return;
    if (!_canSend) {
      if (!_inTest) _queue.clear();
      return;
    }
    _sending = true;
    final batch = List<Map<String, dynamic>>.from(_queue);
    try {
      final res = await (client ?? (_http ??= http.Client()))
          .post(
            Uri.parse('$host/batch/'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'api_key': projectKey, 'batch': batch}),
          )
          .timeout(const Duration(seconds: 10));
      // 2xx: gesendet. 4xx: kaputte Daten, nicht wiederholen.
      if (res.statusCode < 500) _queue.removeRange(0, min(batch.length, _queue.length));
    } catch (_) {
      // offline: später nochmal
    } finally {
      _sending = false;
    }
  }

  static void _installErrorHandlers() {
    final prevFlutter = FlutterError.onError;
    FlutterError.onError = (details) {
      exception(details.exception, details.stack, handled: false, where: 'flutter');
      if (prevFlutter != null) {
        prevFlutter(details);
      } else {
        FlutterError.presentError(details);
      }
    };
    final prevPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      exception(error, stack, handled: false, where: 'platform');
      return prevPlatform?.call(error, stack) ?? false;
    };
  }

  static final _frameRe = RegExp(r'^#\d+\s+(.+?)\s+\((.+?):(\d+)(?::(\d+))?\)$');

  static List<Map<String, Object?>> _frames(StackTrace stack) {
    final out = <Map<String, Object?>>[];
    for (final line in stack.toString().split('\n').take(40)) {
      final m = _frameRe.firstMatch(line.trim());
      if (m == null) continue;
      final path = m.group(2)!;
      out.add({
        'platform': 'dart',
        'function': m.group(1),
        'filename': path.split('/').last,
        'abs_path': path,
        'lineno': int.tryParse(m.group(3)!),
        if (m.group(4) != null) 'colno': int.tryParse(m.group(4)!),
        'in_app': path.startsWith('package:mingalive/'),
      });
    }
    // PostHog erwartet die innerste Zeile zuletzt.
    return out.reversed.toList();
  }

  static String _short(String s, int n) => s.length <= n ? s : '${s.substring(0, n)}…';

  static final _rng = Random.secure();
  static String _uuid() {
    final b = List<int>.generate(16, (_) => _rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  @visibleForTesting
  static void resetForTest() {
    _queue.clear();
    _userId = null;
    _anonId = _uuid();
    _exceptions = 0;
    _seenErrors.clear();
    _lastScreen = null;
    enabled.value = true;
  }
}

class _Lifecycle extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      Analytics.capture('app_backgrounded');
      unawaited(Analytics.flush());
    } else if (state == AppLifecycleState.resumed) {
      Analytics.capture('app_opened', {'resume': true});
    }
  }
}
