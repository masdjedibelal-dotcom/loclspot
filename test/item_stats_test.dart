import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

/// Belal 16.12.: Kennzahlen "gespeichert" und "empfohlen".
void main() {
  late FakeLoclApi api;
  late LoclStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    api = FakeLoclApi(uid: 'u1')
      ..stats = {
        'spot:s1': (42, 9),
        'spot:s2': (3, 12),
        'spot:s3': (4, 2),
        'event:e1': (15, 0),
      };
    store = LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    await store.loadStats();
  });

  test('Zahlen erst ab 10, sonst kein Text', () {
    expect(store.statsText('spot', 's1'), '42× gespeichert');
    expect(store.statsText('spot', 's2'), '12× empfohlen');
    expect(store.statsText('spot', 's3'), isNull);
    expect(store.statsText('spot', 'xx'), isNull);
    expect(store.statsText('event', 'e1'), '15× gespeichert');
  });

  test('Scoring: mehr gespeichert/empfohlen zählt mehr, gedeckelt', () {
    expect(store.socialScore('spot', 's1'), greaterThan(store.socialScore('spot', 's3')));
    expect(store.socialScore('spot', 'xx'), 0);
    api.stats = {'spot:s1': (100000, 100000)};
    expect(store.socialScore('spot', 's1'), lessThanOrEqualTo(3));
  });

  test('Teilen wird gemerkt', () async {
    store.noteShared('event', 'e1');
    await Future<void>.delayed(Duration.zero);
    expect(api.shared, ['event:e1']);
  });
}
