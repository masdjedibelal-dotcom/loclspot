import 'dart:async';
import 'dart:ui' show FrameTiming;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'analytics.dart';

/// Ruckel-Messer (Paket 1, Belal 15.12.): zählt Bilder, die länger als zwei
/// 60-Hz-Bilder (34 ms) brauchen, getrennt nach Seite. Einmal pro Minute geht
/// pro Seite höchstens ein zusammengefasstes Event an PostHog, und nur wenn
/// etwas geruckelt hat. So sehen wir auf echten iPhones (ohne Simulator), wo
/// es hakt und ob Änderungen wirken. Keine Inhalte, nur Zeiten.
class JankMonitor {
  JankMonitor._();
  static final _acc = <String, _Acc>{};
  static Timer? _timer;
  static bool _started = false;

  static void start() {
    if (_started || kIsWeb) return;
    _started = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => flush());
  }

  static void _onTimings(List<FrameTiming> timings) {
    final a = _acc.putIfAbsent(Analytics.currentScreen ?? 'start', _Acc.new);
    for (final t in timings) {
      a.frames++;
      final total = t.totalSpan.inMicroseconds / 1000;
      if (total <= 34) continue;
      a.slow++;
      if (total >= 250) a.freezes++;
      if (total > a.worst) a.worst = total;
      a.build += t.buildDuration.inMicroseconds / 1000;
      a.raster += t.rasterDuration.inMicroseconds / 1000;
    }
  }

  /// Fasst die letzte Minute zusammen und schickt sie (über die Warteschlange).
  static void flush() {
    for (final e in _acc.entries) {
      final a = e.value;
      if (a.slow == 0) continue;
      Analytics.capture('slow_frames', {
        'screen': e.key,
        'frames': a.frames,
        'slow': a.slow,
        'freezes': a.freezes,
        'worst_ms': a.worst.round(),
        'avg_build_ms': (a.build / a.slow).round(),
        'avg_raster_ms': (a.raster / a.slow).round(),
      });
    }
    _acc.clear();
  }

  @visibleForTesting
  static void stop() {
    _timer?.cancel();
    if (_started) SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _started = false;
    _acc.clear();
  }
}

class _Acc {
  int frames = 0, slow = 0, freezes = 0;
  double worst = 0, build = 0, raster = 0;
}
