import 'screens/username_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../design/locl_design.dart';
import 'data/locl_store.dart';
import 'screens/age_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/onboarding_start.dart';
import 'screens/shell_screen.dart';
import 'screens/tour_screen.dart';
import 'widgets/common.dart';

/// Die neue locl-App: Login → Interessen → Tabs.
/// Merkt sich den Modus beim Start, damit ein Umschalten nicht wieder
/// Login und Interessen zeigt.
final bool _startDark = LoclTheme.dark.value;

class LoclApp extends StatelessWidget {
  const LoclApp({super.key, this.store, this.skipIntro = false});
  final LoclStore? store;
  final bool skipIntro;

  @override
  Widget build(BuildContext context) {
    final s = store ?? LoclStore.instance;
    return StoreScope(
      store: s,
      child: ValueListenableBuilder<bool>(
        valueListenable: LoclTheme.dark,
        builder: (context, dark, _) {
          // Beim Umschalten alles neu zeichnen, ohne die Navigation zu verlieren:
          // man bleibt in den Einstellungen statt auf Home zu landen.
          if (dark != _lastDark) {
            _lastDark = dark;
            WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll(context));
          }
          return MaterialApp(
        title: 'dale',
        debugShowCheckedModeBanner: false,
        theme: LoclTheme.light(),
        locale: const Locale('de'),
        supportedLocales: const [Locale('de'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: _Gate(skipIntro: skipIntro || dark != _startDark),
      );
        },
      ),
    );
  }
}

bool _lastDark = _startDark;

void _rebuildAll(BuildContext context) {
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }
  if (context is Element && context.mounted) context.visitChildren(mark);
}

enum _Step { loading, login, interests, permissions, starter, tour, app }

class _Gate extends StatefulWidget {
  const _Gate({required this.skipIntro});
  final bool skipIntro;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  static const _introKey = 'locl_intro_done_v2';
  _Step _step = _Step.loading;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (widget.skipIntro) {
      _step = _Step.app;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.store.load();
      });
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool(_introKey) ?? false;
    if (!mounted) return;
    // Angemeldet, aber Einstieg nicht fertig: direkt zu den Interessen.
    setState(() => _step = done ? _Step.app : (context.store.signedIn ? _Step.interests : _Step.login));
    // Erst im Erlaubnis-Schritt (mit Erklärung) nach dem Standort fragen.
    if (!done) context.store.deferLocation = true;
    context.store.load();
  }

  Future<void> _finishIntro() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_introKey, true);
    if (mounted) setState(() => _step = _Step.app);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      child: _step != _Step.loading && store.signedIn && (store.age == AgeStatus.needed || store.age == AgeStatus.minor)
          ? const AgeScreen(key: ValueKey('age'))
          // Reihenfolge: Login → Nutzername → Interessen → Erlaubnisse → Start.
          : _step != _Step.loading && _step != _Step.login && store.signedIn && store.me != null && store.me!.username == null
              ? const UsernameScreen(key: ValueKey('username'))
              // Anmeldung ist Pflicht (Belal 12.12.): ohne Konto immer Login.
              : _step == _Step.app && !store.signedIn && !widget.skipIntro
                  ? LoginScreen(key: const ValueKey('relogin'), onDone: () => setState(() {}))
              : switch (_step) {
        _Step.loading => Scaffold(key: ValueKey('l'), backgroundColor: LoclColors.cream),
        _Step.login => LoginScreen(key: const ValueKey('login'), onDone: () => setState(() => _step = _Step.interests)),
        _Step.interests => InterestsScreen(
            key: const ValueKey('int'),
            onBack: () => setState(() => _step = _Step.login),
            onDone: () => setState(() => _step = _Step.permissions),
          ),
        _Step.permissions => PermissionsScreen(
            key: const ValueKey('perm'),
            onBack: () => setState(() => _step = _Step.interests),
            onDone: () => setState(() => _step = _Step.starter),
          ),
        _Step.starter => StarterScreen(
            key: const ValueKey('start'),
            onBack: () => setState(() => _step = _Step.permissions),
            onDone: () => setState(() => _step = _Step.tour),
          ),
        // Einführung in 3 großen Schritten (Belal 13.12.), dann die App.
        _Step.tour => TourScreen(key: const ValueKey('tour'), onDone: _finishIntro),
        _Step.app => const ShellScreen(key: ValueKey('app')),
      },
      ),
    );
  }
}
