// Rundgang durch die App im iPhone-Simulator (Workflow ios-simulator-tour.yml).
//
// Meldet sich mit dem Testkonto "Alex" (dale-simtest@example.com) an,
// klickt sich durch alle wichtigen Seiten, hell und dunkel, und lässt vom
// Runner echte Simulator-Screenshots machen (mit Statusleiste 9:41).
// Bricht bei Fehlern nicht ab: alles landet in build/tour/report.txt.
//
// Screenshots: Der Test legt <tmp>/shots/<name>.req an, das Skript im
// Workflow macht `simctl io screenshot` und löscht die Datei wieder.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mingalive/app/data/cached_http.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/push.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/app/routes.dart';
import 'package:mingalive/app/screens/chat_screen.dart';
import 'package:mingalive/app/screens/home_screen.dart';
import 'package:mingalive/app/screens/meetups_screen.dart';
import 'probe.dart';
import 'package:mingalive/app/screens/shell_screen.dart';
import 'package:mingalive/app/widgets/meetup_card.dart';
import 'package:mingalive/config/app_config.dart';
import 'package:mingalive/design/locl_theme.dart';

import '../test/dark_check.dart';
import 'package:mingalive/services/supabase_gate.dart';

const _email = String.fromEnvironment('TEST_EMAIL');
const _password = String.fromEnvironment('TEST_PASSWORD');

/// Marienplatz.
const _munich = (48.1374, 11.5755);

final _report = <String>[];
void _log(String s) {
  _report.add(s);
  // ignore: avoid_print
  print('TOUR: $s');
}

late WidgetTester _t;
final _net = ProbeClient();
final _frames = Frames();
String _mode = 'hell';

Future<void> _wait([int ms = 300]) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await _t.pump(const Duration(milliseconds: 50));
  }
}

/// Fehler aus dem letzten Schritt einsammeln, ohne den Test abzubrechen.
void _collect(String where) {
  Object? e;
  while ((e = _t.takeException()) != null) {
    final first = '$e'.split('\n').take(6).join(' | ');
    _log('FEHLER [$_mode] $where: $first');
  }
}

Future<void> _shot(String name, {int settleMs = 1500}) async {
  await _wait(settleMs);
  _collect(name);
  _checkWhite(name);
  final file = '${const {'dunkel': 'd', 'leer': 'l', 'leer-dunkel': 'ld'}[_mode] ?? 'h'}-$name';
  final dir = Directory('${Directory.systemTemp.path}/shots')..createSync(recursive: true);
  final req = File('${dir.path}/$file.req')..writeAsStringSync(file);
  for (var i = 0; i < 300 && req.existsSync(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  if (req.existsSync()) {
    req.deleteSync();
    _log('KEIN SCREENSHOT $file (Runner hat nicht reagiert)');
  } else {
    _log('Bild $file');
  }
}

/// Helle Flächen und unsichtbarer Text im Dunkelmodus (gleiche Regel wie
/// test/app_flow_test.dart, siehe test/dark_check.dart).
void _checkWhite(String where) {
  if (!_mode.contains('dunkel')) return;
  for (final w in lightSurfaces(_t).toSet().take(5)) {
    _log('WEISS [dunkel] $where: $w');
  }
  for (final w in invisibleTexts(_t).toSet().take(5)) {
    _log('UNSICHTBAR [dunkel] $where: $w');
  }
}

/// Ein Abschnitt des Rundgangs. Fehler werden notiert, dann geht es weiter.
Future<void> _step(String name, Future<void> Function() body) async {
  _log('— $name ($_mode)');
  final mark = _net.log.length;
  _frames.reset();
  final sw = Stopwatch()..start();
  try {
    await body();
  } catch (e, st) {
    _log('ABBRUCH [$_mode] $name: ${'$e'.split('\n').first} @ ${'$st'.split('\n').take(3).join(' | ')}');
  }
  _collect(name);
  _log('${measureLine('$name [$_mode]', _net.log.sublist(mark), _frames.stats())}, Dauer ${sw.elapsedMilliseconds} ms');
  await _home();
}

final _shell = find.byType(ShellScreen, skipOffstage: false);
BuildContext get _ctx => _t.element(_shell);

Future<void> _home() async {
  try {
    if (_shell.evaluate().isEmpty) return;
    Navigator.of(_ctx, rootNavigator: true).popUntil((r) => r.isFirst);
    await _wait(600);
  } catch (_) {}
}

Future<bool> _tap(Finder f, String what) async {
  var none = true;
  try {
    none = f.evaluate().isEmpty;
  } catch (_) {}
  if (none) {
    _log('NICHT GEFUNDEN [$_mode]: $what');
    return false;
  }
  await _t.ensureVisible(f.first);
  await _wait(200);
  await _t.tap(f.first, warnIfMissed: false);
  await _wait(400);
  return true;
}

Future<void> _tab(String label) async {
  await _home();
  const tabs = {'Home': ShellTab.home, 'Entdecken': ShellTab.discover, 'Community': ShellTab.community, 'Profil': ShellTab.profile};
  // Erst echt antippen (prüft die Tab-Leiste), sonst direkt umschalten.
  final f = find.bySemanticsLabel(label);
  if (f.evaluate().isNotEmpty) {
    await _t.tap(f.last, warnIfMissed: false);
    await _wait(800);
  }
  final st = _t.state<ShellScreenState>(_shell);
  if (st.tab != tabs[label]!.index) {
    _log('TAB-LEISTE [$_mode]: Antippen von "$label" hat nicht umgeschaltet');
    st.selectTab(tabs[label]!.index);
  }
  await _wait(800);
}

Future<void> _scroll(double dy) async {
  final s = find.byType(Scrollable);
  if (s.evaluate().isEmpty) return;
  // Den größten sichtbaren Scrollbereich nehmen.
  Element? best;
  var area = 0.0;
  for (final e in s.evaluate()) {
    final b = e.renderObject;
    if (b is RenderBox && b.hasSize && b.attached) {
      final st = e.widget as Scrollable;
      if (st.axisDirection != AxisDirection.down) continue;
      final a = b.size.width * b.size.height;
      if (a > area) {
        area = a;
        best = e;
      }
    }
  }
  if (best == null) return;
  final b = best.renderObject as RenderBox;
  final c = b.localToGlobal(b.size.center(Offset.zero));
  await _t.dragFrom(c, Offset(0, -dy));
  await _wait(700);
}

Future<void> _waitLoaded(LoclStore store, {int maxS = 20}) async {
  for (var i = 0; i < maxS * 4 && store.loading; i++) {
    await _wait(250);
  }
  await _wait(1500);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Rundgang', (tester) async {
    _t = tester;
    final sw = Stopwatch()..start();
    PushService.skipPrompt = true;
    // "Bist du gerade hier?" würde die Home-Bilder verdecken.
    HomeScreen.askHere = false;
    final orig = FlutterError.onError;
    final seen = <String>{};
    FlutterError.onError = (d) {
      final head = d.exceptionAsString().split('\n').first;
      if (seen.add(head)) {
        final st = (d.stack?.toString() ?? '').split('\n').where((l) => l.contains('package:mingalive')).take(4).join(' | ');
        _log('DETAIL [$_mode]: $head ${d.context ?? ''} @ $st');
      }
      orig?.call(d);
    };
    SharedPreferences.setMockInitialValues({'invite_clipboard_checked': true});
    await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey, httpClient: CachedClient(_net));
    _frames.start();
    SupabaseGate.enabled = true;
    final auth = Supabase.instance.client.auth;
    await auth.signOut();
    LoclTheme.dark.value = false;

    final store = LoclStore(locator: () async => _munich);

    // ---------- Einstieg ----------
    await _step('Login', () async {
      await tester.pumpWidget(LoclApp(key: UniqueKey(), store: store));
      await _shot('00-login', settleMs: 2500);
    });

    if (_email.isEmpty || _password.isEmpty) {
      _log('ABBRUCH: TEST_EMAIL/TEST_PASSWORD fehlen');
      _write();
      return;
    }
    try {
      await auth.signInWithPassword(email: _email, password: _password);
      _log('Angemeldet als ${auth.currentUser?.id}');
    } catch (e) {
      _log('ABBRUCH: Anmeldung fehlgeschlagen: $e');
      _write();
      return;
    }

    await _step('Onboarding', () async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(LoclApp(key: UniqueKey(), store: store));
      await _wait(3000);
      if (find.text('Wie sollen dich\nFreunde finden?').evaluate().isNotEmpty) {
        await _shot('01-nutzername');
        await tester.enterText(find.byType(TextField).first, 'alex_dale_test');
        await _wait(1500);
        await _tap(find.text('Weiter'), 'Nutzername Weiter');
        await _wait(2500);
      }
      if (_shell.evaluate().isEmpty && find.text('Worauf hast du Lust?').evaluate().isNotEmpty) {
        await _shot('02-interessen');
        for (final i in ['Laufen', 'Bouldern', 'Kaffee', 'Biergarten', 'Konzerte']) {
          final f = find.text(i);
          if (f.evaluate().isNotEmpty) await _tap(f, 'Interesse $i');
        }
        await _shot('02b-interessen-gewaehlt', settleMs: 500);
        await _tap(find.text('Weiter'), 'Interessen Weiter');
        await _wait(3000);
      }
      if (find.text('Mach gleich mit').evaluate().isNotEmpty) {
        await _shot('03-start', settleMs: 3000);
        await _scroll(500);
        await _shot('03b-start-unten');
        await _tap(find.text('Los geht\'s'), 'Los geht\'s');
      }
      await _waitLoaded(store, maxS: 25);
      // Einführungs-Tour (4 Schritte auf dem Home).
      for (var i = 0; i < 6; i++) {
        await _wait(1500);
        if (find.text('Überspringen').evaluate().isEmpty) break;
        await _shot('04-tour-${i + 1}', settleMs: 600);
        final next = find.text('Weiter').evaluate().isNotEmpty ? find.text('Weiter') : find.text("Los geht's");
        await _tap(next, 'Tour weiter');
      }
      await _shot('09-home-oben', settleMs: 2500);
    });

    if (_shell.evaluate().isEmpty) {
      _log('ABBRUCH: Hauptansicht nicht erreicht');
      _write();
      return;
    }
    _log('Geladen: ${store.nearby.length} Spots, ${store.allMeetups.length} Aktivitäten, ${store.events.length} Events, '
        '${store.publicGroups.length} Gruppen, ${store.forYouLists.length} Listen, ${store.moments.length} Momente');

    // ---------- Hell: kompletter Rundgang mit Aktionen ----------
    await _tour(store, full: true);

    // ---------- Dunkel ----------
    _mode = 'dunkel';
    LoclTheme.dark.value = true;
    await _wait(1500);
    await _tour(store, full: false);
    LoclTheme.dark.value = false;
    _mode = 'hell';
    await _wait(1000);
    // "App leer" (Test-Schalter): wie eine echte neue Person ohne Bots.
    await store.setDemoHidden(true);
    _mode = 'leer';
    await _wait(1500);
    _log('Leer: ${store.nearby.length} Spots, ${store.allMeetups.length} Aktivitäten, ${store.events.length} Events, '
        '${store.publicGroups.length} Gruppen, ${store.forYouLists.length} Listen, ${store.moments.length} Momente');
    await _tour(store, full: false);
    await store.setDemoHidden(false);
    _mode = 'hell';
    await _wait(1000);
    // Schnelllauf vor dem Hochladen (Belal 15.12.): ohne Senior-Prüfung
    // (_checks), die kostet viele Places-Aufrufe und ~1 Std.
    if (const bool.fromEnvironment('TOUR_CHECKS')) await _checks(store);
    // Zum Schluss, weil iOS dabei nach der Kamera fragt.
    await _step('Kamera', () async {
      unawaited(LoclRoutes.camera(_ctx));
      await _shot('91-kamera', settleMs: 2500);
    });

    // Aufräumen: Aktivität wieder verlassen.
    if (_joined != null) {
      try {
        final m = store.allMeetups.firstWhere((x) => x.id == _joined!.id, orElse: () => _joined!);
        if (store.joinedMeetup(m)) await store.toggleMeetup(m);
        _log('Aufgeräumt: Aktivität ${m.id} verlassen');
      } catch (e) {
        _log('Aufräumen fehlgeschlagen: $e');
      }
    }
    _log('Fertig nach ${sw.elapsed.inSeconds} s');
    _write();
  }, timeout: const Timeout(Duration(minutes: 120)));
}

LoclMeetup? _joined;

Future<void> _tour(LoclStore store, {required bool full}) async {
  // Home ist seit 15.12. nur noch Karte + Blatt "Heute in …" (PR 70/82).
  final sheetHead = find.bySemanticsLabel(RegExp('^Heute in .*auf- oder zuklappen'));
  await _step('Home Karte', () async {
    await _tab('Home');
    await _shot('10-home', settleMs: 6000);
    if (full) {
      // Karussell seitlich wischen.
      final pv = find.byType(PageView);
      if (pv.evaluate().isNotEmpty) {
        await _t.drag(pv.first, const Offset(-300, 0));
        await _shot('10b-home-karussell', settleMs: 2000);
      }
    }
    // Blatt aufklappen: ganze Liste.
    if (await _tap(sheetHead, 'Blatt Heute in')) {
      await _shot('11-home-liste', settleMs: 1500);
      await _scroll(700);
      await _shot('12-home-liste-2');
      if (full) {
        await _scroll(900);
        await _shot('13-home-liste-ende');
      }
      await _home();
      if (sheetHead.evaluate().isNotEmpty) await _tap(sheetHead, 'Blatt zuklappen');
    }
  });

  if (full) {
    await _step('Home Lust-Leiste', () async {
      await _tab('Home');
      for (final mood in ['Draußen', 'Essen']) {
        final f = find.text(mood);
        if (f.evaluate().isNotEmpty) {
          await _tap(f, 'Stimmung $mood');
          await _shot('14-home-${mood == 'Draußen' ? 'draussen' : 'essen'}', settleMs: 3000);
          await _tap(find.text(mood), 'Stimmung $mood aus');
        } else {
          _log('NICHT GEFUNDEN [$_mode]: Stimmung $mood');
        }
      }
    });
    await _step('Große Karte', () async {
      unawaited(LoclRoutes.map(_ctx));
      await _shot('15-karte-gross', settleMs: 6000);
    });
  }

  await _step('Spot', () async {
    final spots = [...store.namedNearby]..sort((a, b) => (store.live[b.id] ?? 0).compareTo(store.live[a.id] ?? 0));
    if (spots.isEmpty) return _log('KEIN INHALT: keine Spots in der Nähe');
    unawaited(LoclRoutes.spot(_ctx, spots.first));
    await _shot('20-spot', settleMs: 3500);
    await _scroll(600);
    await _shot('21-spot-2');
    if (full) {
      await _scroll(800);
      await _shot('22-spot-3');
    }
  });

  await _step('Aktivität', () async {
    final all = store.allMeetups.where((m) => !m.isGesuch).toList()
      ..sort((a, b) => b.joiners.length.compareTo(a.joiners.length));
    if (all.isEmpty) return _log('KEIN INHALT: keine Aktivitäten');
    final m = all.firstWhere((m) => m.spotId != null && m.host.id != store.userId, orElse: () => all.first);
    unawaited(showMeetup(_ctx, m));
    await _shot('30-aktivitaet', settleMs: 3000);
    await _scroll(600);
    await _shot('31-aktivitaet-2');
    if (full && !store.joinedMeetup(m)) {
      if (await _tap(find.text('Bin dabei'), 'Bin dabei')) {
        _joined = m;
        await _wait(2500);
        // Mitteilungs-Abfrage o. ä. wegdrücken, falls ein Blatt aufgeht.
        await _shot('32-aktivitaet-dabei');
      }
    }
    Navigator.of(_ctx, rootNavigator: true).popUntil((r) => r.isFirst);
    final fresh = store.allMeetups.firstWhere((x) => x.id == m.id, orElse: () => m);
    unawaited(Navigator.of(_ctx).push(MaterialPageRoute(builder: (_) => ChatScreen.meetup(meetup: fresh))));
    await _shot('33-aktivitaets-chat', settleMs: 3500);
    if (full) {
      final plus = find.bySemanticsLabel(RegExp('Teilen|Mehr|Anhang|Plus'));
      if (plus.evaluate().isNotEmpty) {
        await _t.tap(plus.last, warnIfMissed: false);
        await _shot('34-chat-plus');
      }
    }
  });

  await _step('Alle Aktivitäten', () async {
    unawaited(Navigator.of(_ctx).push(MaterialPageRoute(builder: (_) => const MeetupsScreen())));
    await _shot('35-alle-aktivitaeten', settleMs: 2500);
  });

  await _step('Aktivität starten', () async {
    unawaited(startMeetupAnywhere(_ctx));
    await _shot('36-aktivitaet-starten', settleMs: 2000);
    if (full) {
      await _scroll(600);
      await _shot('37-aktivitaet-starten-2');
    }
  });

  await _step('Event', () async {
    if (store.events.isEmpty) return _log('KEIN INHALT: keine Events');
    unawaited(LoclRoutes.event(_ctx, store.events.first));
    await _shot('40-event', settleMs: 3000);
    if (full) {
      await _scroll(600);
      await _shot('41-event-2');
    }
  });

  await _step('Events-Seite', () async {
    unawaited(LoclRoutes.events(_ctx));
    await _shot('42-events', settleMs: 3000);
    if (full) {
      await _scroll(900);
      await _shot('43-events-2');
    }
  });

  await _step('Entdecken', () async {
    await _tab('Entdecken');
    await _shot('50-entdecken', settleMs: 2500);
    await _scroll(700);
    await _shot('51-entdecken-2');
    if (full) {
      await _scroll(800);
      await _shot('52-entdecken-3');
      await _scroll(900);
      await _shot('53-entdecken-4');
    }
  });

  await _step('Liste', () async {
    final lists = [...store.forYouLists]..sort((a, b) => (b.coverUrl == null ? 0 : 1).compareTo(a.coverUrl == null ? 0 : 1));
    if (lists.isEmpty) return _log('KEIN INHALT: keine Listen');
    unawaited(LoclRoutes.list(_ctx, lists.first));
    await _shot('54-liste', settleMs: 3500);
    await _scroll(600);
    await _shot('55-liste-2');
  });

  await _step('Meine Listen', () async {
    unawaited(LoclRoutes.lists(_ctx));
    await _shot('58-listen', settleMs: 2500);
    if (full) {
      await _scroll(800);
      await _shot('59-listen-2');
    }
  });

  if (full) {
    await _step('Tag planen', () async {
      unawaited(LoclRoutes.trip(_ctx));
      await _shot('56-tag-planen', settleMs: 2000);
    });
    await _step('Suche', () async {
      unawaited(LoclRoutes.search(_ctx));
      await _shot('57-suche', settleMs: 1500);
    });
  }

  await _step('Community', () async {
    await _tab('Community');
    await _shot('60-community', settleMs: 2500);
    await _scroll(700);
    await _shot('61-community-2');
  });

  await _step('Gruppe', () async {
    final gs = [...store.publicGroups]..sort((a, b) {
        final c = (b.coverUrl == null ? 0 : 1).compareTo(a.coverUrl == null ? 0 : 1);
        return c != 0 ? c : b.memberCount.compareTo(a.memberCount);
      });
    if (gs.isEmpty) return _log('KEIN INHALT: keine Gruppen');
    unawaited(LoclRoutes.group(_ctx, gs.first));
    await _shot('62-gruppe', settleMs: 3000);
    await _scroll(600);
    await _shot('63-gruppe-2');
    if (full) {
      await _scroll(800);
      await _shot('64-gruppe-3');
    }
  });

  await _step('Postfach', () async {
    unawaited(LoclRoutes.inbox(_ctx));
    await _shot('70-postfach', settleMs: 2500);
  });

  await _step('Glocke', () async {
    unawaited(LoclRoutes.bell(_ctx));
    await _shot('71-glocke', settleMs: 2500);
  });

  await _step('Profil', () async {
    await _tab('Profil');
    await _shot('80-profil', settleMs: 2500);
    await _scroll(700);
    await _shot('81-profil-2');
  });

  await _step('Einstellungen', () async {
    unawaited(LoclRoutes.settings(_ctx));
    await _shot('82-einstellungen', settleMs: 1500);
    await _scroll(700);
    await _shot('83-einstellungen-2');
    if (full) {
      await _scroll(900);
      await _shot('84-einstellungen-3');
    }
  });

  await _step('Freunde', () async {
    unawaited(LoclRoutes.friends(_ctx));
    await _shot('85-freunde', settleMs: 2000);
  });

  await _step('Person', () async {
    final m = store.allMeetups.isEmpty ? null : store.allMeetups.first;
    if (m == null) return;
    unawaited(LoclRoutes.person(_ctx, m.host));
    await _shot('86-person', settleMs: 2500);
  });

  await _step('Momente', () async {
    final by = store.momentsBySpot;
    if (by.isEmpty) return _log('KEIN INHALT: keine Momente');
    unawaited(LoclRoutes.moments(_ctx, by.keys.take(3).toList()));
    await _shot('90-moment', settleMs: 3000);
  });

  await _tab('Home');
}

void _write() {
  try {
    final f = File('${Directory.systemTemp.path}/shots/report.txt');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(_report.join('\n'));
  } catch (_) {}
}

// ---------------------------------------------------------------------------
// Senior-Prüfung (Belal 14.12.): Ladezustände, lange Listen, große Schrift,
// langsames Netz, offline und ein frischer Start. Bilder heißen p-…
// ---------------------------------------------------------------------------

final _loader = find.byWidgetPredicate((w) {
  final n = w.runtimeType.toString();
  return w is CircularProgressIndicator || n == 'CupertinoActivityIndicator' || n.contains('Skeleton') || n == '_LoadingRow' || n == 'StartLoading';
});

/// Wartet, bis keine Ladeanzeige mehr zu sehen ist, und notiert die Zeit.
Future<int> _loaded(String what, {int maxMs = 15000}) async {
  final sw = Stopwatch()..start();
  await _wait(150);
  while (sw.elapsedMilliseconds < maxMs) {
    if (_loader.evaluate().isEmpty) {
      _log('LADEN [$_mode] $what: ${sw.elapsedMilliseconds} ms');
      return sw.elapsedMilliseconds;
    }
    await _wait(100);
  }
  final types = _loader.evaluate().map((e) => e.widget.runtimeType.toString()).toSet().join(', ');
  _log('HÄNGT [$_mode] $what: nach ${maxMs ~/ 1000} s noch Ladeanzeige ($types)');
  return maxMs;
}

ScrollPosition? _mainScroll() {
  ScrollableState? best;
  var area = 0.0;
  for (final e in find.byType(Scrollable).evaluate()) {
    final b = e.renderObject;
    final st = (e as StatefulElement).state as ScrollableState;
    if (b is RenderBox && b.hasSize && b.attached && st.axisDirection == AxisDirection.down) {
      final a = b.size.width * b.size.height;
      if (a > area) {
        area = a;
        best = st;
      }
    }
  }
  return best?.position;
}

/// Scrollt bis ganz unten. Prüft: kommt man ans Ende, lädt unten etwas nach,
/// ruckelt es dabei.
Future<void> _scrollToEnd(String name, {int maxSwipes = 40}) async {
  var swipes = 0;
  var last = -1.0;
  _frames.reset();
  while (swipes < maxSwipes) {
    final pos = _mainScroll();
    if (pos == null) break;
    if ((pos.pixels - last).abs() < 2 && swipes > 0) break;
    last = pos.pixels;
    await _scroll(1400);
    swipes++;
  }
  final pos = _mainScroll();
  final f = _frames.stats();
  _log('LANG [$_mode] $name: ${swipes >= maxSwipes ? 'KEIN ENDE nach' : 'Ende nach'} $swipes Wischern, '
      'Höhe ${pos == null ? '?' : (pos.maxScrollExtent + pos.viewportDimension).round()} px, '
      'Bilder ${f.$1}, >32ms ${f.$2}, >100ms ${f.$3}, schlimmstes ${f.$4} ms');
  await _shot('p-$name-ende', settleMs: 800);
}

Future<void> _checks(LoclStore store) async {
  // 1) Lange Seiten bis zum Ende.
  await _step('Ende: Alle Aktivitäten', () async {
    unawaited(Navigator.of(_ctx).push(MaterialPageRoute(builder: (_) => const MeetupsScreen())));
    await _loaded('Alle Aktivitäten');
    await _scrollToEnd('alle-aktivitaeten');
  });
  await _step('Ende: Events', () async {
    unawaited(LoclRoutes.events(_ctx));
    await _loaded('Events');
    await _scrollToEnd('events');
  });
  await _step('Ende: Alle Listen', () async {
    unawaited(LoclRoutes.lists(_ctx));
    await _loaded('Alle Listen');
    await _scrollToEnd('listen');
  });
  await _step('Ende: Home', () async {
    await _tab('Home');
    await _scrollToEnd('home');
  });
  await _step('Ende: Entdecken', () async {
    await _tab('Entdecken');
    await _scrollToEnd('entdecken');
  });
  await _step('Ende: Community', () async {
    await _tab('Community');
    await _scrollToEnd('community');
  });
  await _step('Ende: Gruppe', () async {
    if (store.publicGroups.isEmpty) return;
    final g = ([...store.publicGroups]..sort((a, b) => b.memberCount.compareTo(a.memberCount))).first;
    unawaited(LoclRoutes.group(_ctx, g));
    await _loaded('Gruppe ${g.name}');
    await _scrollToEnd('gruppe');
  });
  await _step('Ende: Postfach', () async {
    unawaited(LoclRoutes.inbox(_ctx));
    await _loaded('Postfach');
    await _scrollToEnd('postfach');
  });

  // 3) Langsames Netz (3 s pro Anfrage): Was sieht man, während es lädt?
  final spots = store.namedNearby.skip(3).take(2).toList();
  final groups = store.publicGroups.skip(2).take(1).toList();
  CachedClient.fresh();
  _net.delayMs = 3000;
  await _step('Langsam: Spot', () async {
    if (spots.isEmpty) return;
    unawaited(LoclRoutes.spot(_ctx, spots.first));
    await _shot('p-langsam-spot', settleMs: 600);
    await _loaded('Spot bei langsamem Netz', maxMs: 25000);
    await _shot('p-langsam-spot-fertig', settleMs: 300);
  });
  await _step('Langsam: Gruppe', () async {
    if (groups.isEmpty) return;
    unawaited(LoclRoutes.group(_ctx, groups.first));
    await _shot('p-langsam-gruppe', settleMs: 600);
    await _loaded('Gruppe bei langsamem Netz', maxMs: 25000);
  });
  await _step('Langsam: Postfach', () async {
    unawaited(LoclRoutes.inbox(_ctx));
    await _shot('p-langsam-postfach', settleMs: 600);
    await _loaded('Postfach bei langsamem Netz', maxMs: 25000);
  });
  _net.delayMs = 0;

  // 4) Offline: keine Endlos-Ladeanzeige, verständliche Meldung, kein Absturz.
  CachedClient.fresh();
  _net.offline = true;
  await _step('Offline: Spot', () async {
    if (spots.length < 2) return;
    unawaited(LoclRoutes.spot(_ctx, spots.last));
    await _loaded('Spot offline', maxMs: 12000);
    await _shot('p-offline-spot', settleMs: 500);
  });
  await _step('Offline: Aktualisieren im Home', () async {
    await _tab('Home');
    // Wie Runterziehen: alles neu laden.
    try {
      await store.refreshNearby().timeout(const Duration(seconds: 15));
    } catch (e) {
      _log('Offline Aktualisieren: $e');
    }
    await _shot('p-offline-home', settleMs: 1500);
  });
  await _step('Offline: Aktivität starten', () async {
    unawaited(startMeetupAnywhere(_ctx));
    await _shot('p-offline-starten', settleMs: 1500);
  });
  await _step('Offline: Chat', () async {
    final m = store.allMeetups.isEmpty ? null : store.allMeetups.first;
    if (m == null) return;
    unawaited(Navigator.of(_ctx).push(MaterialPageRoute(builder: (_) => ChatScreen.meetup(meetup: m))));
    await _loaded('Chat offline', maxMs: 12000);
    await _shot('p-offline-chat', settleMs: 500);
  });
  _net.offline = false;
  await _step('Wieder online', () async {
    await _tab('Home');
    try {
      await store.refreshNearby().timeout(const Duration(seconds: 20));
    } catch (e) {
      _log('FEHLER Wieder online: $e');
    }
    await _shot('p-online-wieder', settleMs: 1500);
  });

  // 5) Frischer Start ohne gemerkte Daten (wie App neu öffnen).
  await _step('Neustart', () async {
    CachedClient.fresh();
    final fresh = LoclStore(locator: () async => _munich);
    final sw = Stopwatch()..start();
    final mark = _net.log.length;
    await _t.pumpWidget(const SizedBox());
    await _t.pumpWidget(LoclApp(key: UniqueKey(), store: fresh));
    await _wait(300);
    await _shot('p-neustart-0-3s', settleMs: 0);
    for (var i = 0; i < 120 && (fresh.loading || fresh.nearby.isEmpty); i++) {
      await _wait(250);
    }
    _log('LADEN Neustart bis Daten da: ${sw.elapsedMilliseconds} ms, ${_net.log.length - mark} Anfragen');
    await _loaded('Neustart bis keine Ladeanzeige');
    _log('LADEN Neustart gesamt: ${sw.elapsedMilliseconds} ms');
    await _shot('p-neustart-fertig', settleMs: 500);
  });

  // Zuletzt: Nach dem Zurücksetzen der Schriftgröße verliert der
  // Simulator Buchstaben in den Bildern (Glyphen-Cache). Darum am Ende.
  // Große Schrift (iOS "Größerer Text", etwa die vorletzte Stufe).
  final pd = _t.platformDispatcher;
  pd.textScaleFactorTestValue = 1.4;
  await _wait(800);
  await _step('Große Schrift: Home', () async {
    await _tab('Home');
    await _shot('p-gross-home', settleMs: 1500);
    await _scroll(700);
    await _shot('p-gross-home-2');
  });
  await _step('Große Schrift: Aktivität', () async {
    final all = store.allMeetups.where((m) => !m.isGesuch).toList();
    if (all.isEmpty) return;
    unawaited(showMeetup(_ctx, all.first));
    await _shot('p-gross-aktivitaet', settleMs: 2500);
  });
  await _step('Große Schrift: Spot', () async {
    if (store.namedNearby.isEmpty) return;
    unawaited(LoclRoutes.spot(_ctx, store.namedNearby.first));
    await _shot('p-gross-spot', settleMs: 2500);
  });
  await _step('Große Schrift: Entdecken', () async {
    await _tab('Entdecken');
    await _shot('p-gross-entdecken', settleMs: 1500);
  });
  await _step('Große Schrift: Community', () async {
    await _tab('Community');
    await _shot('p-gross-community', settleMs: 1500);
  });
  await _step('Große Schrift: Profil', () async {
    await _tab('Profil');
    await _shot('p-gross-profil', settleMs: 1500);
  });
  await _step('Große Schrift: Aktivität starten', () async {
    unawaited(startMeetupAnywhere(_ctx));
    await _shot('p-gross-starten', settleMs: 1500);
  });
  pd.clearTextScaleFactorTestValue();
  await _wait(800);

}
