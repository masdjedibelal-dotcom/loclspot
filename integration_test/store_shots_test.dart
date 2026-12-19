// Store-Bilder im iPhone-Simulator (Workflow ios-simulator-tour.yml mit
// Eingabe test=integration_test/store_shots_test.dart).
//
// Nur hell, nur die Seiten, die in App Store und Website gezeigt werden,
// jeweils mit den schönsten echten Inhalten (Orte mit eigenem Foto, Events
// mit Bild, Listen und Gruppen mit Titelbild). Belal 17.12.: Rohbilder für
// die neuen Store-Screenshots selbst machen. Bilder heißen s-…
//
// Screenshots wie im Rundgang: <tmp>/shots/<name>.req, der Runner macht
// `simctl io screenshot` (Statusleiste 9:41) und löscht die Datei.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/push.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/app/routes.dart';
import 'package:mingalive/app/screens/home_screen.dart';
import 'package:mingalive/app/screens/meetups_screen.dart';
import 'package:mingalive/app/screens/shell_screen.dart';
import 'package:mingalive/app/widgets/meetup_card.dart';
import 'package:mingalive/config/app_config.dart';
import 'package:mingalive/design/locl_theme.dart';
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

Future<void> _wait([int ms = 300]) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await _t.pump(const Duration(milliseconds: 50));
  }
}

void _collect(String where) {
  Object? e;
  while ((e = _t.takeException()) != null) {
    _log('FEHLER $where: ${'$e'.split('\n').take(4).join(' | ')}');
  }
}

Future<void> _shot(String name, {int settleMs = 2500}) async {
  await _wait(settleMs);
  _collect(name);
  final file = 's-$name';
  final dir = Directory('${Directory.systemTemp.path}/shots')..createSync(recursive: true);
  final req = File('${dir.path}/$file.req')..writeAsStringSync(file);
  for (var i = 0; i < 300 && req.existsSync(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  if (req.existsSync()) {
    req.deleteSync();
    _log('KEIN SCREENSHOT $file');
  } else {
    _log('Bild $file');
  }
}

final _shell = find.byType(ShellScreen, skipOffstage: false);
BuildContext get _ctx => _t.element(_shell);

Future<void> _home() async {
  try {
    if (_shell.evaluate().isEmpty) return;
    Navigator.of(_ctx, rootNavigator: true).popUntil((r) => r.isFirst);
    await _wait(800);
  } catch (_) {}
}

Future<void> _step(String name, Future<void> Function() body) async {
  _log('— $name');
  try {
    await body();
  } catch (e, st) {
    _log('ABBRUCH $name: ${'$e'.split('\n').first} @ ${'$st'.split('\n').take(3).join(' | ')}');
  }
  _collect(name);
  await _home();
}

Future<bool> _tap(Finder f, String what) async {
  if (f.evaluate().isEmpty) {
    _log('NICHT GEFUNDEN: $what');
    return false;
  }
  await _t.ensureVisible(f.first);
  await _wait(200);
  await _t.tap(f.first, warnIfMissed: false);
  await _wait(500);
  return true;
}

Future<void> _tab(ShellTab tab) async {
  await _home();
  _t.state<ShellScreenState>(_shell).selectTab(tab.index);
  await _wait(1200);
}

Future<void> _scroll(double dy) async {
  Element? best;
  var area = 0.0;
  for (final e in find.byType(Scrollable).evaluate()) {
    final b = e.renderObject;
    if (b is RenderBox && b.hasSize && b.attached && (e.widget as Scrollable).axisDirection == AxisDirection.down) {
      final a = b.size.width * b.size.height;
      if (a > area) {
        area = a;
        best = e;
      }
    }
  }
  if (best == null) return;
  final b = best.renderObject as RenderBox;
  await _t.dragFrom(b.localToGlobal(b.size.center(Offset.zero)), Offset(0, -dy));
  await _wait(800);
}

void _write() {
  try {
    final f = File('${Directory.systemTemp.path}/shots/report.txt');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(_report.join('\n'));
  } catch (_) {}
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Store-Bilder', (tester) async {
    _t = tester;
    PushService.skipPrompt = true;
    HomeScreen.askHere = false;
    SharedPreferences.setMockInitialValues({'invite_clipboard_checked': true});
    await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
    SupabaseGate.enabled = true;
    final auth = Supabase.instance.client.auth;
    await auth.signOut();
    LoclTheme.dark.value = false;
    var store = LoclStore(locator: () async => _munich);

    // ---------- Story vor dem Login ----------
    await _step('Story', () async {
      await tester.pumpWidget(LoclApp(key: UniqueKey(), store: store));
      await _wait(3000);
      for (var i = 0; i < 4; i++) {
        await _shot('00-story-${i + 1}', settleMs: 1500);
        if (!await _tap(find.text('Weiter'), 'Story Weiter')) break;
        await _wait(600);
      }
      await _shot('00-login', settleMs: 1500);
    });

    if (_email.isEmpty || _password.isEmpty) {
      _log('ABBRUCH: TEST_EMAIL/TEST_PASSWORD fehlen');
      return _write();
    }
    try {
      await auth.signInWithPassword(email: _email, password: _password);
    } catch (e) {
      _log('ABBRUCH: Anmeldung fehlgeschlagen: $e');
      return _write();
    }
    // Einstieg (Interessen, Spots, Start) hat Alex schon hinter sich.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('locl_intro_done_v2', true);
    await prefs.setBool('dale_story_seen_v1', true);
    // Frischer Store: der erste hat wegen Einstieg den Standort zurückgestellt.
    store = LoclStore(locator: () async => _munich);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(LoclApp(key: UniqueKey(), store: store));
    for (var i = 0; i < 100 && store.loading; i++) {
      await _wait(250);
    }
    await _wait(8000);
    // Einführungs-Tour wegklicken, falls sie kommt.
    for (var i = 0; i < 6 && find.text('Überspringen').evaluate().isNotEmpty; i++) {
      await _tap(find.text('Überspringen'), 'Tour überspringen');
      await _wait(800);
    }
    if (_shell.evaluate().isEmpty) {
      await _shot('99-kein-home', settleMs: 500);
      _log('ABBRUCH: Hauptansicht nicht erreicht');
      return _write();
    }
    _log('Geladen: ${store.nearby.length} Spots, ${store.events.length} Events, ${store.publicGroups.length} Gruppen, '
        '${store.forYouLists.length} Listen, ${store.allMeetups.length} Aktivitäten');

    // ---------- Home ----------
    await _step('Home', () async {
      await _tab(ShellTab.home);
      await _shot('10-home', settleMs: 8000);
      for (final f in ['Kaffee', 'Essen', 'Drinks', 'Draußen', 'Events']) {
        if (find.text(f).evaluate().isEmpty) continue;
        await _tap(find.text(f), 'Filter $f');
        await _shot('11-home-${f.toLowerCase()}', settleMs: 6000);
        final pv = find.byType(PageView);
        if (pv.evaluate().isNotEmpty) {
          await _t.drag(pv.first, const Offset(-300, 0));
          await _shot('11-home-${f.toLowerCase()}-b', settleMs: 3000);
        }
        await _tap(find.text(f), 'Filter $f aus');
        await _wait(2000);
      }
      final head = find.bySemanticsLabel(RegExp('^Heute in .*auf- oder zuklappen'));
      if (await _tap(head, 'Blatt')) {
        await _shot('12-home-liste', settleMs: 3000);
        await _scroll(500);
        await _shot('12-home-liste-2', settleMs: 2500);
      }
    });

    // ---------- Orte mit eigenem Foto ----------
    await _step('Orte', () async {
      final spots = store.namedNearby.where((s) => s.photo != null).toList()
        ..sort((a, b) => (a.isTop ? 0 : 1).compareTo(b.isTop ? 0 : 1));
      _log('Orte mit Foto: ${spots.length}');
      for (final s in spots.take(4)) {
        unawaited(LoclRoutes.spot(_ctx, s));
        await _shot('20-spot-${spots.indexOf(s) + 1}', settleMs: 4500);
        await _home();
      }
    });

    // ---------- Events mit Bild ----------
    await _step('Events', () async {
      final evs = store.events.where((e) => e.imageUrl != null).toList();
      for (var i = 0; i < evs.length && i < 3; i++) {
        unawaited(LoclRoutes.event(_ctx, evs[i]));
        await _shot('30-event-${i + 1}', settleMs: 4500);
        await _home();
      }
      unawaited(LoclRoutes.events(_ctx));
      await _shot('31-events', settleMs: 4500);
    });

    // ---------- Picks ----------
    await _step('Picks', () async {
      await _tab(ShellTab.discover);
      await _shot('40-picks', settleMs: 4500);
      await _scroll(600);
      await _shot('40-picks-2', settleMs: 2500);
      await _scroll(700);
      await _shot('40-picks-3', settleMs: 2500);
    });
    await _step('Liste', () async {
      final lists = [...store.forYouLists]..sort((a, b) => (b.coverUrl == null ? 0 : 1).compareTo(a.coverUrl == null ? 0 : 1));
      for (var i = 0; i < lists.length && i < 3; i++) {
        unawaited(LoclRoutes.list(_ctx, lists[i]));
        await _shot('41-liste-${i + 1}', settleMs: 4500);
        await _home();
      }
    });
    await _step('Tag planen', () async {
      unawaited(LoclRoutes.trip(_ctx));
      await _shot('42-tag-planen', settleMs: 12000);
    });

    // ---------- Community ----------
    await _step('Community', () async {
      await _tab(ShellTab.community);
      await _shot('50-community', settleMs: 4500);
      await _scroll(600);
      await _shot('50-community-2', settleMs: 2500);
    });
    await _step('Gruppe', () async {
      final gs = [...store.publicGroups.where((g) => g.coverUrl != null)]..sort((a, b) => b.memberCount.compareTo(a.memberCount));
      for (var i = 0; i < gs.length && i < 3; i++) {
        unawaited(LoclRoutes.group(_ctx, gs[i]));
        await _shot('51-gruppe-${i + 1}', settleMs: 4500);
        await _home();
      }
    });

    // ---------- Leute und Aktivitäten ----------
    await _step('Connections', () async {
      unawaited(LoclRoutes.friends(_ctx));
      await _shot('60-connections', settleMs: 4500);
    });
    await _step('Person', () async {
      final hosts = store.allMeetups.map((m) => m.host).where((p) => p.id != store.userId).toList();
      if (hosts.isEmpty) return _log('KEIN INHALT: keine Person');
      unawaited(LoclRoutes.person(_ctx, hosts.first));
      await _shot('61-person', settleMs: 4500);
    });
    await _step('Aktivitäten', () async {
      unawaited(Navigator.of(_ctx).push(MaterialPageRoute(builder: (_) => const MeetupsScreen())));
      await _shot('70-aktivitaeten', settleMs: 4000);
      final ms = store.allMeetups.where((m) => !m.isGesuch).toList()..sort((a, b) => b.joiners.length.compareTo(a.joiners.length));
      if (ms.isNotEmpty) {
        await _home();
        unawaited(showMeetup(_ctx, ms.first));
        await _shot('71-aktivitaet', settleMs: 4000);
      }
    });
    await _step('Aktivität starten', () async {
      unawaited(startMeetupAnywhere(_ctx));
      await _shot('72-starten', settleMs: 2500);
      for (final w in ['Kaffee', 'Morgen']) {
        if (find.text(w).evaluate().isNotEmpty) await _tap(find.text(w), 'Starten $w');
      }
      await _shot('72-starten-2', settleMs: 1500);
    });
    await _step('Postfach', () async {
      unawaited(LoclRoutes.inbox(_ctx));
      await _shot('80-postfach', settleMs: 4000);
    });
    await _step('Profil', () async {
      await _tab(ShellTab.profile);
      await _shot('81-profil', settleMs: 4000);
    });

    _log('Fertig');
    _write();
  }, timeout: const Timeout(Duration(minutes: 60)));
}
