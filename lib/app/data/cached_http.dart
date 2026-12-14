import 'dart:async';
import 'package:http/http.dart' as http;

/// Performance (Belal 14.12.): Lesende Datenbank-Abfragen (GET) werden kurz
/// gemerkt. Öffnet man dieselbe Spot-, Gruppen- oder Profilseite gleich
/// nochmal, kommt die Antwort sofort aus dem Speicher. Gleiche Anfragen, die
/// zur selben Zeit laufen, gehen nur einmal raus.
///
/// Sobald die App selbst etwas schreibt (POST, PATCH, DELETE …), ist der
/// Speicher leer, damit man die eigene Änderung sofort sieht. Chats und
/// Reaktionen werden nie gemerkt.
class CachedClient extends http.BaseClient {
  CachedClient([http.Client? inner, this.ttl = const Duration(seconds: 30)]) : _inner = inner ?? http.Client() {
    current = this;
  }

  /// Der aktive Client, damit "Runterziehen zum Aktualisieren" frisch lädt.
  static CachedClient? current;

  /// Gemerktes vergessen: nächste Abfragen gehen wieder raus.
  static void fresh() => current?.clear();

  final http.Client _inner;
  final Duration ttl;
  final Map<String, _Entry> _done = {};
  final Map<String, Future<_Entry>> _running = {};

  static const _never = ['messages', 'message_reactions', 'meetup_reads', 'chat', '/auth/', '/storage/', '/functions/'];

  bool _cacheable(http.BaseRequest r) {
    if (r.method != 'GET') return false;
    final u = r.url.toString();
    return u.contains('/rest/v1/') && !_never.any(u.contains);
  }

  /// Schreibt die Anfrage etwas? Lesende RPCs und Edge Functions (Google)
  /// zählen nicht.
  bool _writes(http.BaseRequest r) {
    if (r.method == 'GET' || r.method == 'HEAD') return false;
    final u = r.url.toString();
    if (u.contains('/functions/') || u.contains('/auth/')) return false;
    // Senior-Check 14.12.: Nachrichten, Gelesen-Stand und Reaktionen merken
    // wir nie, also muss Schreiben dort auch nichts vergessen. Vorher leerte
    // ein offener Chat (Gelesen alle 5 s) ständig den ganzen Speicher.
    if (u.contains('/rest/v1/') && _never.any(u.contains)) return false;
    if (u.contains('/rpc/')) return u.contains('accept_invite') || u.contains('transfer_group');
    return true;
  }

  String _key(http.BaseRequest r) => '${r.url}|${r.headers['Authorization'] ?? r.headers['authorization'] ?? ''}|${r.headers['Range'] ?? ''}|${r.headers['Prefer'] ?? ''}';

  void clear() {
    _done.clear();
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_cacheable(request)) {
      if (_writes(request)) clear();
      return _inner.send(request);
    }
    final key = _key(request);
    final hit = _done[key];
    if (hit != null && DateTime.now().difference(hit.at) < ttl) return hit.response(request);
    final entry = await (_running[key] ??= _fetch(request).whenComplete(() {
          _running.remove(key);
        }));
    return entry.response(request);
  }

  Future<_Entry> _fetch(http.BaseRequest request) async {
    final res = await _inner.send(request);
    final body = await res.stream.toBytes();
    final e = _Entry(res.statusCode, Map.of(res.headers), body, res.reasonPhrase);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      _done[_key(request)] = e;
      if (_done.length > 300) _done.remove(_done.keys.first);
    }
    return e;
  }

  @override
  void close() => _inner.close();
}

class _Entry {
  _Entry(this.status, this.headers, this.body, this.reason);
  final int status;
  final Map<String, String> headers;
  final List<int> body;
  final String? reason;
  final DateTime at = DateTime.now();

  http.StreamedResponse response(http.BaseRequest request) => http.StreamedResponse(
        Stream.value(body),
        status,
        contentLength: body.length,
        request: request,
        headers: headers,
        reasonPhrase: reason,
      );
}

/// Für "Runterziehen zum Aktualisieren": erst Gemerktes vergessen, dann laden.
Future<void> Function() freshThen(Future<void> Function() load) => () {
      CachedClient.fresh();
      return load();
    };
