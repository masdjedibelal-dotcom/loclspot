import '../data/share_track.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/trip_planner.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/common.dart';
import '../widgets/home_parts.dart' show placeColors;
import '../widgets/spot_map.dart' show categoryIcon;
import '../widgets/trip_map.dart';
import 'package:share_plus/share_plus.dart';

/// "Plan mir den Tag" (Belal 14.12.): erst auswählen wie im Home (Wann,
/// worauf Lust, mit wem, optional ein Satz), dann ein Lade-Bildschirm über
/// alles, dann der fertige Tag mit Uhrzeiten, Ortsfotos und zwei Knöpfen.
class TripScreen extends StatefulWidget {
  const TripScreen({super.key, this.prompt});
  final String? prompt;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

enum _Phase { pick, loading, result }

class _TripScreenState extends State<TripScreen> {
  late final _text = TextEditingController(text: widget.prompt ?? '');
  late _Phase _phase = widget.prompt != null && widget.prompt!.trim().isNotEmpty ? _Phase.loading : _Phase.pick;
  TripPlan? _plan;

  String _when = 'Jetzt';
  final Set<String> _likes = {};
  String _with = 'Mit Freunden';
  double _km = 2;

  // Belal 14.12.: Umkreis um den eigenen Standort wählen.
  static const _radii = [('Um die Ecke · 1 km', 1.0, DaleIcons.walk), ('Zu Fuß · 2 km', 2.0, DaleIcons.walk), ('Mit dem Rad · 5 km', 5.0, DaleIcons.route), ('Ganze Stadt · 15 km', 15.0, DaleIcons.car)];
  final Set<int> _swapping = {};

  static const _whens = [('Jetzt', DaleIcons.live), ('Heute Abend', DaleIcons.nightlife), ('Morgen', DaleIcons.today), ('Wochenende', DaleIcons.event)];
  static const _likeOptions = [
    ('Kaffee', DaleIcons.cafe),
    ('Brunch', DaleIcons.food),
    ('Draußen', DaleIcons.outdoor),
    ('Kultur', DaleIcons.culture),
    ('Sport', DaleIcons.sport),
    ('Gut essen', DaleIcons.food),
    ('Drinks', DaleIcons.bar),
    ('Feiern', DaleIcons.nightlife),
    ('Shoppen', DaleIcons.shopping),
    ('Neue Leute', DaleIcons.friends),
    ('Entspannt', DaleIcons.walk),
    ('Günstig', DaleIcons.check),
  ];
  static const _withs = [('Allein', DaleIcons.alone), ('Zu zweit', DaleIcons.friends), ('Mit Freunden', DaleIcons.groups)];

  @override
  void initState() {
    super.initState();
    if (_phase == _Phase.loading) WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _ready => _likes.isNotEmpty || _text.text.trim().isNotEmpty;

  /// Sinnvolle Startzeit: jetzt (nächste halbe Stunde, nachts erst 10 Uhr),
  /// heute Abend 18 Uhr, morgen 10 Uhr, Wochenende Samstag 11 Uhr.
  (String, String) _start() {
    final now = context.store.now;
    String hhmm(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    switch (_when) {
      case 'Heute Abend':
        return ('heute', now.hour >= 18 ? hhmm(now.hour + (now.minute >= 30 ? 1 : 0), now.minute >= 30 ? 0 : 30) : '18:00');
      case 'Morgen':
        return ('morgen', '10:00');
      case 'Wochenende':
        return ('am Samstag', '11:00');
      default:
        if (now.hour < 7) return ('heute', '10:00');
        final t = now.add(Duration(minutes: 30 - now.minute % 30));
        return ('heute', hhmm(t.hour, t.minute));
    }
  }

  String _prompt() {
    final (day, from) = _start();
    return [
      'Wann: $_when ($day ab $from Uhr).',
      if (_likes.isNotEmpty) 'Lust auf: ${_likes.join(', ')}.',
      'Mit wem: $_with.',
      if (_text.text.trim().isNotEmpty) 'Wunsch: ${_text.text.trim()}.',
      'Erster Stopp um $from, danach realistische Uhrzeiten in 30-Minuten-Schritten mit Zeit für Wege.',
    ].join(' ');
  }

  Future<void> _run() async {
    FocusScope.of(context).unfocus();
    setState(() => _phase = _Phase.loading);
    final prompt = widget.prompt != null && _plan == null && _likes.isEmpty ? widget.prompt!.trim() : _prompt();
    try {
      final plan = await context.store.planTrip(prompt, km: _km);
      if (mounted) {
        setState(() {
          _plan = plan;
          _phase = plan.stops.isEmpty ? _Phase.pick : _Phase.result;
        });
        if (plan.stops.isEmpty) showLoclSnack(context, 'Dafür haben wir gerade nichts gefunden. Versuch es mit anderen Wünschen.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _phase = _Phase.pick);
        showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: switch (_phase) {
            _Phase.pick => KeyedSubtree(key: const ValueKey('pick'), child: _pick()),
            _Phase.loading => const _Loading(key: ValueKey('loading')),
            _Phase.result => KeyedSubtree(key: const ValueKey('result'), child: _result()),
          },
        ),
      );

  // ------------------------------------------------------------ Auswahl

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 22, 0, 10),
        child: Text(title, style: LoclType.heading.copyWith(fontSize: 18)),
      );

  Widget _pick() {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 4), child: const Row(children: [BackButtonRound()])),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
            const SizedBox(height: 14),
            Text('Plan mir den Tag', style: LoclType.title.copyWith(fontSize: 34)),
            const SizedBox(height: 6),
            Text('Wähl aus, worauf du Lust hast. dale plant dir den Tag mit Spots in deiner Nähe.',
                style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.grey)),
            _section('Wann?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (l, i) in _whens) _Chip(label: l, icon: i, selected: _when == l, onTap: () => setState(() => _when = l)),
            ]),
            _section('Worauf hast du Lust?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (l, i) in _likeOptions)
                _Chip(
                  label: l,
                  icon: i,
                  selected: _likes.contains(l),
                  onTap: () => setState(() => _likes.contains(l) ? _likes.remove(l) : _likes.add(l)),
                ),
            ]),
            _section('Wo?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (l, km, i) in _radii) _Chip(label: l, icon: i, selected: _km == km, onTap: () => setState(() => _km = km)),
            ]),
            _section('Mit wem?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (l, i) in _withs) _Chip(label: l, icon: i, selected: _with == l, onTap: () => setState(() => _with = l)),
            ]),
            _section('Noch was?'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: LoclColors.line)),
              // Belal 14.12.: gleich groß wie ein Beschreibungsfeld.
              child: TextField(
                controller: _text,
                maxLength: 300,
                maxLines: 6,
                minLines: 4,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                style: LoclType.text.copyWith(fontSize: 15),
                decoration: const InputDecoration(
                  hintText: 'z. B. nicht zu teuer, mit Blick aufs Wasser',
                  border: InputBorder.none,
                  counterText: '',
                ),
              ),
            ),
          ]),
        ),
        // Ausgegraut ohne Grund wirkte kaputt (Simulator-Test 14.12.).
        if (!_ready)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text('Wähl oben, worauf du Lust hast, oder schreib einen Wunsch.',
                textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 13)),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 12),
          child: LoclButton(
            label: 'Tag planen',
            icon: DaleIcons.foryou,
            expand: true,
            onPressed: _ready
                ? () async {
                    if (!await ensureSignedIn(context)) return;
                    if (mounted) unawaited(_run());
                  }
                : null,
          ),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------ Ergebnis

  /// Einen Ort im fertigen Plan austauschen, Rest bleibt. Belal 15.12.:
  /// vorher kurz sagen können, was man stattdessen sucht (optional).
  Future<void> _swap(int i) async {
    final plan = _plan;
    if (plan == null) return;
    final wish = await _askWish(plan.stops[i]);
    if (wish == null || !mounted) return;
    setState(() => _swapping.add(i));
    final store = context.store;
    final planner = TripPlanner(store);
    var r = await planner.swap(plan, i, km: _km, wish: wish);
    if (r.stop == null) {
      await store.loadTripPool(_km < 5 ? 5 : _km);
      r = await planner.swap(plan, i, km: _km < 5 ? 5 : _km, wish: wish);
    }
    final next = r.stop;
    if (next != null) {
      final s = next.spotId == null ? null : store.spot(next.spotId!);
      if (s != null) await store.ensureCovers([s]).timeout(const Duration(seconds: 4), onTimeout: () {});
    }
    if (!mounted) return;
    setState(() {
      _swapping.remove(i);
      if (next != null) {
        final stops = [...plan.stops]..[i] = next;
        _plan = TripPlan(title: plan.title, prompt: plan.prompt, stops: stops);
      }
    });
    if (next == null) {
      showLoclSnack(context, 'Hier gibt es gerade keinen anderen passenden Spot.');
    } else if (!r.ai) {
      showLoclSnack(context, 'Dein Wunsch ging gerade nicht. Hier ein anderer guter Spot.');
    }
  }

  static const _wishIdeas = ['Eher ruhig', 'Lieber vegetarisch', 'Günstiger', 'Draußen', 'Mit Aussicht', 'Näher dran'];

  /// Kleines Blatt: Wunsch eintippen oder antippen. Leer = einfach ein
  /// anderer guter Spot (ohne KI). Null = abgebrochen.
  Future<String?> _askWish(TripStop stop) {
    final text = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(c).bottom),
        child: SafeArea(
          child: StatefulBuilder(
            builder: (c, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Anderer Spot statt ${stop.title}', maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.pageTitle),
              const SizedBox(height: 6),
              Text('Was suchst du stattdessen? Leer lassen geht auch.', style: LoclType.meta.copyWith(fontSize: 14)),
              const SizedBox(height: 14),
              TextField(
                controller: text,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onChanged: (_) => set(() {}),
                onSubmitted: (v) => Navigator.pop(c, v.trim()),
                decoration: loclInput('Dein Wunsch', hint: 'z. B. eher was Ruhiges, lieber vegetarisch'),
              ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final w in _wishIdeas)
                  _Chip(
                    label: w,
                    icon: DaleIcons.foryou,
                    selected: text.text.trim() == w,
                    onTap: () => set(() => text.text = text.text.trim() == w ? '' : w),
                  ),
              ]),
              const SizedBox(height: 18),
              LoclButton(
                label: text.text.trim().isEmpty ? 'Anderen Spot zeigen' : 'Passenden Spot finden',
                icon: Icons.shuffle_rounded,
                expand: true,
                onPressed: () => Navigator.pop(c, text.text.trim()),
              ),
            ]),
          ),
        ),
      ),
    ).whenComplete(() => WidgetsBinding.instance.addPostFrameCallback((_) => text.dispose()));
  }

  Widget _result() {
    final plan = _plan!;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 4), child: Row(children: [
              const BackButtonRound(),
              const Spacer(),
              // Belal 14.12.: oben rechts neu planen.
              TextButton(
                onPressed: () => setState(() => _phase = _Phase.pick),
                child: Text('Ändern', style: LoclType.textStrong.copyWith(fontSize: 14)),
              ),
              const SizedBox(width: 4),
              // Gleiche Wünsche, neu gemischt.
              LoclButton(
                label: 'Neu mischen',
                icon: Icons.shuffle_rounded,
                variant: LoclButtonVariant.soft,
                onPressed: () => unawaited(_run()),
              ),
            ])),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
            const SizedBox(height: 14),
            Text(plan.title, style: LoclType.title.copyWith(fontSize: 34, height: 1.05)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in [_when, ..._likes, _with, _radii.firstWhere((r) => r.$2 == _km).$1.split(' · ').last])
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: LoclColors.line)),
                  child: Text(t, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                ),
            ]),
            const SizedBox(height: 16),
            // Belal 15.12.: kleiner Kartenausschnitt mit den Stopps (Bild, Antippen = echte Karte).
            TripMapPreview(spots: [
              for (final st in plan.stops)
                if (context.store.spot(st.spotId ?? '') case final sp? when sp.lat != null) sp,
            ]),
            const SizedBox(height: 20),
            for (var i = 0; i < plan.stops.length; i++) _stop(plan.stops[i], i, i == plan.stops.length - 1),
          ]),
        ),
        // Zwei Knöpfe mit Symbol (Belal 14.12.).
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 12),
          child: Row(children: [
            Expanded(
              child: LoclButton(
                label: 'Als Liste speichern',
                icon: Icons.bookmark_add_outlined,
                expand: true,
                onPressed: () async {
                  if (!await ensureSignedIn(context)) return;
                  if (!mounted) return;
                  try {
                    final l = await context.store.saveTripAsList(plan);
                    if (mounted) LoclRoutes.list(context, l, draft: true);
                  } catch (_) {
                    if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            LoclButton(
              label: 'Teilen',
              icon: Icons.ios_share_rounded,
              variant: LoclButtonVariant.soft,
              onPressed: () => SharePlus.instance.shareAs('day_plan', ShareParams(text: '${plan.title}\n${plan.stops.map((s) => '${s.time} ${s.title}').join('\n')}')),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _stop(TripStop s, int i, bool last) {
    final store = context.store;
    final spot = store.spot(s.spotId ?? '');
    final img = spot == null ? null : store.coverFor(spot);
    if (spot != null && img == null) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers([spot]));
    final (bg, fg) = placeColors(spot?.category ?? 'other');
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Zeitleiste: Uhrzeit im Kreis, Linie zum nächsten Stopp.
        SizedBox(
          width: 56,
          child: Column(children: [
            Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: i == 0 ? LoclColors.pink : const Color(0xFF111111), borderRadius: BorderRadius.circular(15)),
              child: Text(s.time, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
            if (!last)
              Expanded(
                child: Container(
                  width: 2,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(color: LoclColors.line, borderRadius: BorderRadius.circular(1)),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Pressable(
              onTap: spot == null ? null : () => LoclRoutes.spot(context, spot),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: LoclColors.card,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: LoclColors.dark ? null : const [BoxShadow(color: Color(0x0F111111), blurRadius: 14, offset: Offset(0, 4))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // Foto des Orts.
                  SizedBox(
                    height: 130,
                    child: Stack(fit: StackFit.expand, children: [
                      Container(color: bg, alignment: Alignment.center, child: DaleIcon(categoryIcon(spot?.category ?? 'other'), size: 34, color: fg)),
                      if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Semantics(
                          button: true,
                          label: 'Anderen Spot vorschlagen',
                          child: GestureDetector(
                            onTap: _swapping.contains(i) ? null : () => _swap(i),
                            child: Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                              child: _swapping.contains(i)
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF111111)))
                                  : const Icon(Icons.shuffle_rounded, size: 18, color: Color(0xFF111111)),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 10,
                        top: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                          child: Text(s.kind.toUpperCase(),
                              style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: const Color(0xFF111111))),
                        ),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 18)),
                      if (spot?.distanceKm != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(spot!.distanceText, style: LoclType.meta.copyWith(fontSize: 12)),
                        ),
                      if (s.note.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(s.note, style: LoclType.text.copyWith(fontSize: 14, height: 1.4, color: LoclColors.grey)),
                      ],
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Auswahl-Chip mit Symbol wie die Filter im Home.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.icon, required this.selected, required this.onTap});
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 42,
            padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFF111111) : LoclColors.white,
              borderRadius: BorderRadius.circular(21),
              border: Border.all(color: selected ? const Color(0xFF111111) : LoclColors.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              DaleIcon(icon, size: 20, color: selected ? Colors.white : LoclColors.ink),
              const SizedBox(width: 6),
              Text(label, style: LoclType.textStrong.copyWith(fontSize: 14, color: selected ? Colors.white : LoclColors.ink)),
            ]),
          ),
        ),
      );
}

/// Lade-Bildschirm über alles, bis der ganze Plan da ist.
class _Loading extends StatefulWidget {
  const _Loading({super.key});
  @override
  State<_Loading> createState() => _LoadingState();
}

class _LoadingState extends State<_Loading> {
  static const _steps = ['Suche Spots in deiner Nähe …', 'Prüfe, was offen hat …', 'Plane die Wege …', 'Setze die Uhrzeiten …'];
  static const _icons = [DaleIcons.cafe, DaleIcons.outdoor, DaleIcons.culture, DaleIcons.food, DaleIcons.bar, DaleIcons.nightlife];
  int _k = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 1400), (_) {
      if (mounted) setState(() => _k++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        color: LoclColors.violet,
        alignment: Alignment.center,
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
          Text('Dein Tag entsteht', textAlign: TextAlign.center, style: LoclType.title.copyWith(fontSize: 28, color: Colors.white)),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(_steps[_k % _steps.length],
                key: ValueKey(_k % _steps.length),
                textAlign: TextAlign.center,
                style: LoclType.text.copyWith(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
          ),
        ]),
      );
}
