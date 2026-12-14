import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mingalive/app/data/cached_http.dart';

void main() {
  test('Lesende Abfragen werden gemerkt, Schreiben leert den Speicher', () async {
    var calls = 0;
    final c = CachedClient(MockClient((r) async {
      calls++;
      return http.Response('[$calls]', 200);
    }));
    final u = Uri.parse('https://x.supabase.co/rest/v1/spots?id=eq.1');
    expect((await c.get(u)).body, '[1]');
    expect((await c.get(u)).body, '[1]');
    expect(calls, 1);
    // Gleichzeitige gleiche Anfragen gehen nur einmal raus.
    final both = await Future.wait([c.get(Uri.parse('$u&a=1')), c.get(Uri.parse('$u&a=1'))]);
    expect(both.map((r) => r.body).toSet().length, 1);
    expect(calls, 2);
    // Chats nie gemerkt.
    final chat = Uri.parse('https://x.supabase.co/rest/v1/meetup_messages?x=1');
    await c.get(chat);
    await c.get(chat);
    expect(calls, 4);
    // Eigene Änderung: danach frisch.
    await c.post(Uri.parse('https://x.supabase.co/rest/v1/spots'), body: '{}');
    expect((await c.get(u)).body, '[6]');
    // Lesende RPCs leeren nicht.
    await c.post(Uri.parse('https://x.supabase.co/rest/v1/rpc/my_badge'), body: '{}');
    expect((await c.get(u)).body, '[6]');
    // Gelesen-Stand und Nachrichten schreiben leert nicht (offener Chat, alle 5 s).
    await c.post(Uri.parse('https://x.supabase.co/rest/v1/meetup_reads'), body: '{}');
    await c.patch(Uri.parse('https://x.supabase.co/rest/v1/direct_messages?id=eq.1'), body: '{}');
    expect((await c.get(u)).body, '[6]');
  });
}
