// Messfühler für den Simulator-Rundgang: Netz-Anfragen, Ladezeiten, Ruckler.
//
// Achtung beim Lesen der Zahlen: Integration-Tests laufen im Simulator im
// Debug-Modus. Bildzeiten sind dort 3–10x langsamer als im echten Build.
// Sie taugen nur zum Vergleich der Seiten untereinander (welche Seite ruckelt
// am meisten), nicht als absolute Werte. Netz-Anfragen und Ladezeiten sind
// dagegen echt (gleiches Supabase wie im Build).
import 'dart:async';
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:flutter/scheduler.dart';
import 'package:http/http.dart' as http;

class Req {
  Req(this.method, this.path, this.ms, this.bytes, this.status);
  final String method, path;
  final int ms, bytes, status;
}

/// Unter dem CachedClient: sieht nur Anfragen, die wirklich ins Netz gehen.
class ProbeClient extends http.BaseClient {
  ProbeClient() : _inner = http.Client();
  final http.Client _inner;

  /// Netz aus: jede Anfrage scheitert wie im Flugmodus.
  bool offline = false;

  /// Künstlich langsames Netz (ms pro Anfrage), für Ladezustände.
  int delayMs = 0;

  final List<Req> log = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    final sw = Stopwatch()..start();
    final path = _short(r.url);
    if (offline) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      log.add(Req(r.method, path, sw.elapsedMilliseconds, 0, -1));
      throw const SocketException('Offline (Test)');
    }
    if (delayMs > 0) await Future<void>.delayed(Duration(milliseconds: delayMs));
    final res = await _inner.send(r);
    final body = await res.stream.toBytes();
    log.add(Req(r.method, path, sw.elapsedMilliseconds, body.length, res.statusCode));
    return http.StreamedResponse(Stream.value(body), res.statusCode,
        headers: res.headers, reasonPhrase: res.reasonPhrase, request: r, contentLength: body.length);
  }

  static String _short(Uri u) {
    final p = u.path.replaceFirst('/rest/v1/', '').replaceFirst('/functions/v1/', 'fn:');
    final sel = u.queryParameters['select'];
    return sel == null ? p : '$p?${sel.length > 40 ? '${sel.substring(0, 40)}…' : sel}';
  }

  @override
  void close() => _inner.close();
}

/// Sammelt Bildzeiten (Build + Raster) seit [reset].
class Frames {
  final List<FrameTiming> _all = [];
  void start() => SchedulerBinding.instance.addTimingsCallback(_all.addAll);
  void reset() => _all.clear();

  /// (Bilder gesamt, über 32 ms, über 100 ms, schlimmstes in ms)
  (int, int, int, int) stats() {
    var slow = 0, verySlow = 0, worst = 0;
    for (final f in _all) {
      final ms = (f.totalSpan.inMicroseconds / 1000).round();
      if (ms > 32) slow++;
      if (ms > 100) verySlow++;
      if (ms > worst) worst = ms;
    }
    return (_all.length, slow, verySlow, worst);
  }
}

/// Eine Zeile pro Abschnitt: Anfragen, Datenmenge, langsamste Anfrage, Ruckler.
String measureLine(String name, List<Req> reqs, (int, int, int, int) f) {
  final kb = reqs.fold<int>(0, (a, r) => a + r.bytes) ~/ 1024;
  final slowest = reqs.isEmpty ? null : (reqs.toList()..sort((a, b) => b.ms.compareTo(a.ms))).first;
  final dup = <String, int>{};
  for (final r in reqs) {
    dup[r.path] = (dup[r.path] ?? 0) + 1;
  }
  final dups = dup.entries.where((e) => e.value > 2).map((e) => '${e.key} x${e.value}').take(3).join(', ');
  final errs = reqs.where((r) => r.status >= 400).map((r) => '${r.status} ${r.path}').take(3).join(', ');
  return 'MESS $name: ${reqs.length} Anfragen, $kb KB'
      '${slowest == null ? '' : ', langsamste ${slowest.ms} ms (${slowest.path})'}'
      ', Bilder ${f.$1}, >32ms ${f.$2}, >100ms ${f.$3}, schlimmstes ${f.$4} ms'
      '${dups.isEmpty ? '' : ' | DOPPELT: $dups'}'
      '${errs.isEmpty ? '' : ' | HTTP-FEHLER: $errs'}';
}
