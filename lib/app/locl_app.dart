import 'data/analytics.dart';
import 'data/invite_check.dart';
import 'dart:async';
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
import 'screens/onboarding_spots.dart';
import 'screens/story_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/waitlist_screen.dart';
import 'widgets/common.dart';
import 'widgets/event_kinds.dart';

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
    // Event-Arten für "Diese Events nicht zeigen" (Onboarding, Einstellungen).
    s.eventKindOf ??= (e) => EventKind.of(e).id;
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
        scaffoldMessengerKey: loclMessengerKey,
        navigatorObservers: [_snackObserver],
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
final _snackObserver = SnackOnRouteChange();

void _rebuildAll(BuildContext context) {
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }
  if (context is Element && context.mounted) context.visitChildren(mark);
}

enum _Step { loading, story, login, interests, spots, starter, app }

class _Gate extends StatefulWidget {
  const _Gate({required this.skipIntro});
  final bool skipIntro;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  static const _introKey = 'locl_intro_done_v2';
  // App-Story vor dem Login (Belal 17.12.), nur beim allerersten Start.
  static const _storyKey = 'dale_story_seen_v1';
  _Step _step = _Step.loading;

  // Start-Ladebildschirm (Belal 14.12.): nur, wenn die ersten Daten nach dem
  // Start länger als einen Moment brauchen, und nur einmal pro App-Start.
  bool _splash = false;
  bool _splashDone = false;
  Timer? _splashTimer;
  Timer? _splashMax;

  void _checkSplash(LoclStore store) {
    if (_splashDone || widget.skipIntro || _step != _Step.app) return;
    if (!store.loading) {
      _splashDone = true;
      _splashTimer?.cancel();
      _splashMax?.cancel();
      if (_splash) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _splash = false) : null);
      return;
    }
    _splashTimer ??= Timer(const Duration(milliseconds: 350), () {
      if (!mounted || _splashDone || !context.store.loading) return;
      setState(() => _splash = true);
      _splashMax = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() {
          _splash = false;
          _splashDone = true;
        });
      });
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _splashMax?.cancel();
    super.dispose();
  }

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
    final storySeen = prefs.getBool(_storyKey) ?? false;
    if (!mounted) return;
    // Angemeldet, aber Einstieg nicht fertig: direkt zu den Interessen.
    // Ohne Konto beim ersten Start zuerst die Story, dann der Login.
    setState(() => _step = done
        ? _Step.app
        : (context.store.signedIn ? _Step.interests : (storySeen ? _Step.login : _Step.story)));
    // Standort erst nach den Interessen fragen (dann laden die Vorschläge).
    if (!done) context.store.deferLocation = true;
    context.store.load();
  }

  Future<void> _finishStory() async {
    Analytics.capture('story_completed');
    if (mounted) setState(() => _step = _Step.login);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_storyKey, true);
  }

  Future<void> _finishIntro() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_introKey, true);
    Analytics.capture('onboarding_completed');
    if (mounted) setState(() => _step = _Step.app);
    // Eingeladen? Einmal nachfragen (Code aus Link oder Zwischenablage).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) InviteCheck.run(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        _checkSplash(store);
        return _ClearSnackOnSwitch(
          child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      child: _step != _Step.loading && store.signedIn && (store.age == AgeStatus.needed || store.age == AgeStatus.minor)
          ? const AgeScreen(key: ValueKey('age'))
          // Reihenfolge: Login → Nutzername → Interessen → Start (K17/K18).
          : _step != _Step.loading && _step != _Step.login && store.signedIn && store.me != null && store.me!.username == null
              ? const UsernameScreen(key: ValueKey('username'))
              // Anmeldung ist Pflicht (Belal 12.12.): ohne Konto immer Login.
              : _step == _Step.app && !store.signedIn && !widget.skipIntro
                  ? LoginScreen(key: const ValueKey('relogin'), onDone: () => setState(() {}))
              // Belal 15.12.: außerhalb von München Warteliste statt App
              // (nach Login und Interessen, damit man ein Konto hat).
              : (_step == _Step.starter || _step == _Step.app) && store.outsideRegion
                  ? const WaitlistScreen(key: ValueKey('waitlist'))
              : switch (_step) {
        _Step.loading => Scaffold(key: ValueKey('l'), backgroundColor: LoclColors.cream),
        _Step.story => StoryScreen(key: const ValueKey('story'), onDone: _finishStory),
        _Step.login => LoginScreen(key: const ValueKey('login'), showProgress: true, onDone: () => setState(() => _step = _Step.interests)),
        // K17: keine Erlaubnis-Seite mehr. Standort fragt iOS jetzt beim ersten
        // Laden der Vorschläge, Mitteilungen nach dem ersten "Bin dabei".
        _Step.interests => InterestsScreen(
            key: const ValueKey('int'),
            onBack: () => setState(() => _step = _Step.login),
            onDone: () {
              unawaited(store.relocate());
              setState(() => _step = _Step.spots);
            },
          ),
        // People (Belal 16.12.): Lieblingsspots je Kategorie.
        _Step.spots => FavSpotsScreen(
            key: const ValueKey('spots'),
            onBack: () => setState(() => _step = _Step.interests),
            onDone: () => setState(() => _step = _Step.starter),
          ),
        // K18: keine Tour mehr, stattdessen ein Hinweis am Plus (CoachMark, nur beim ersten Mal).
        _Step.starter => StarterScreen(
            key: const ValueKey('start'),
            onBack: () => setState(() => _step = _Step.spots),
            onDone: _finishIntro,
          ),
        _Step.app => Stack(key: const ValueKey('app'), children: [
            if (store.inPreview)
              Column(children: [
                const RegionPreviewBanner(),
                Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: const ShellScreen())),
              ])
            else
              const ShellScreen(),
            IgnorePointer(
              ignoring: !_splash,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: _splash ? const StartLoading(key: ValueKey('splash')) : const SizedBox.shrink(),
              ),
            ),
          ]),
      },
        ),
        );
      },
    );
  }
}

/// Einstiegs-Schritte (Nutzername, Interessen, Start …) sind keine Routen:
/// beim Wechsel des Schritts Toasts ebenfalls wegräumen (Belal 15.12.).
class _ClearSnackOnSwitch extends StatefulWidget {
  const _ClearSnackOnSwitch({required this.child});
  final AnimatedSwitcher child;
  @override
  State<_ClearSnackOnSwitch> createState() => _ClearSnackOnSwitchState();
}

class _ClearSnackOnSwitchState extends State<_ClearSnackOnSwitch> {
  @override
  void didUpdateWidget(_ClearSnackOnSwitch old) {
    super.didUpdateWidget(old);
    if (old.child.child?.key != widget.child.child?.key) {
      WidgetsBinding.instance.addPostFrameCallback((_) => clearLoclSnack());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Ladebildschirm beim ersten Laden nach dem Start: Logo, wechselnde
/// Sticker-Symbole und kurze Schritte, wie bei "Plan mir den Tag".
class StartLoading extends StatefulWidget {
  const StartLoading({super.key});
  @override
  State<StartLoading> createState() => _StartLoadingState();
}

class _StartLoadingState extends State<StartLoading> {
  static const _steps = ['Wir schauen, was um dich los ist …', 'Wir suchen Spots in deiner Nähe …', 'Wir laden Momente und Aktivitäten …'];
  static const _icons = [DaleIcons.live, DaleIcons.cafe, DaleIcons.outdoor, DaleIcons.bar, DaleIcons.culture, DaleIcons.friends];
  int _k = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      if (mounted) setState(() => _k++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
        color: LoclColors.violet,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: c),
                child: Transform.rotate(
                  key: ValueKey(_k),
                  angle: _k.isEven ? -0.12 : 0.12,
                  child: Container(
                    width: 110,
                    height: 110,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32)),
                    child: DaleIcon(_icons[_k % _icons.length], size: 56, color: LoclColors.pink),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              const DaleWordmark(size: 48, color: Colors.white),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Text(_steps[_k % _steps.length],
                    key: ValueKey(_k % _steps.length),
                    textAlign: TextAlign.center,
                    style: LoclType.text.copyWith(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
              ),
            ]),
          ),
        ),
      );
}
