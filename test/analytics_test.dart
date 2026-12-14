import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/analytics.dart';

void main() {
  setUp(Analytics.resetForTest);

  test('Ereignisse tragen nur feste Eigenschaften und keine Ortung', () {
    Analytics.capture('activity_started', {'kind': 'activity', 'has_spot': true, 'leer': null});
    final e = Analytics.queued.single;
    expect(e['event'], 'activity_started');
    final p = e['properties'] as Map;
    expect(p['kind'], 'activity');
    expect(p.containsKey('leer'), isFalse);
    expect(p['\$geoip_disable'], isTrue);
    // Vor dem Login: keine Personenprofile.
    expect(p['\$process_person_profile'], isFalse);
  });

  test('Login verknüpft die Sitzungs-ID mit dem Konto', () {
    Analytics.capture('app_opened');
    final anon = Analytics.queued.first['distinct_id'];
    Analytics.identify('user-1');
    final id = Analytics.queued.last;
    expect(id['event'], '\$identify');
    expect(id['distinct_id'], 'user-1');
    expect((id['properties'] as Map)['\$anon_distinct_id'], anon);
    Analytics.capture('moment_posted');
    expect(Analytics.queued.last['distinct_id'], 'user-1');
    expect((Analytics.queued.last['properties'] as Map).containsKey('\$process_person_profile'), isFalse);
  });

  test('Abmelden: neue zufällige Sitzungs-ID', () {
    Analytics.identify('user-1');
    Analytics.identify(null);
    Analytics.capture('x');
    expect(Analytics.queued.last['distinct_id'], isNot('user-1'));
  });

  test('Schalter aus: nichts wird gesammelt', () {
    Analytics.enabled.value = false;
    Analytics.capture('spot_opened');
    Analytics.exception(StateError('kaputt'), StackTrace.current);
    expect(Analytics.queued, isEmpty);
  });

  test('Fehler im PostHog-Format, gleiche Fehler nur einmal', () {
    Analytics.exception(StateError('kaputt'), StackTrace.current, handled: true, where: 'test');
    Analytics.exception(StateError('kaputt'), StackTrace.current, handled: true, where: 'test');
    expect(Analytics.queued.length, 1);
    final p = Analytics.queued.single['properties'] as Map;
    final ex = (p['\$exception_list'] as List).single as Map;
    expect(ex['type'], 'StateError');
    expect((ex['mechanism'] as Map)['handled'], isTrue);
    final frames = ((ex['stacktrace'] as Map)['frames'] as List).cast<Map>();
    expect(frames, isNotEmpty);
    expect(frames.last['filename'], 'analytics_test.dart');
  });

  test('Seitenaufrufe doppelt hintereinander zählen einmal', () {
    Analytics.screen('spot');
    Analytics.screen('spot');
    Analytics.screen('tab_home');
    expect(Analytics.queued.map((e) => (e['properties'] as Map)['\$screen_name']), ['spot', 'tab_home']);
  });
}
