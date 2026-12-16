import '../data/share_track.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/day_builder.dart' show kmBetween;
import '../data/live_now.dart' show reachTextFor;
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
  String _with = 'Zu zweit';

  /// Zeitraum in Stunden ab Mitternacht (24 = Mitternacht, 26 = 2 Uhr nachts).
  /// Belal 15.12.: von–bis wählen statt nur "Wann".
  late RangeValues _range = _defaultRange(_when);

  /// Fortbewegung bestimmt den Umkreis (ersetzt die alte "Wo?"-Zeile).
  String _mode = 'Zu Fuß';

  /// Genauere Auswahl je Kategorie: 1 = will ich, -1 = lieber nicht.
  final Map<String, int> _fine = {};
  final Set<String> _moods = {};
  final Set<int> _swapping = {};

  static const _whens = [('Jetzt', DaleIcons.live), ('Heute Abend', DaleIcons.nightlife), ('Morgen', DaleIcons.today), ('Wochenende', DaleIcons.event)];
  static const _modes = [('Zu Fuß', DaleIcons.walk), ('Rad', DaleIcons.route), ('Auto', DaleIcons.car)];
  static const _likeOptions = [
    ('Kaffee', DaleIcons.cafe),
    ('Brunch', DaleIcons.food),
    ('Gut essen', DaleIcons.food),
    ('Draußen', DaleIcons.outdoor),
    ('Kultur', DaleIcons.culture),
    ('Drinks', DaleIcons.bar),
    ('Feiern', DaleIcons.nightlife),
    ('Shoppen', DaleIcons.shopping),
    ('Sport', DaleIcons.sport),
  ];

  /// Was genau? Erscheint nur, wenn die Kategorie gewählt ist.
  static const _fineOptions = {
    'Gut essen': ['Italienisch', 'Asiatisch', 'Vegetarisch', 'Vegan', 'Burger', 'Bayerisch', 'Sushi', 'Street Food', 'Fine Dining'],
    'Brunch': ['Süß', 'Herzhaft', 'Vegan', 'Draußen sitzen'],
    'Kaffee': ['Specialty', 'Mit Kuchen', 'Zum Arbeiten', 'Draußen sitzen'],
    'Drinks': ['Cocktails', 'Wein', 'Craft-Bier', 'Biergarten', 'Rooftop'],
    'Feiern': ['Bar', 'Club', 'Techno', 'Live-Musik', 'Rooftop', 'Studentisch'],
    'Kultur': ['Museum', 'Galerie', 'Theater', 'Kino', 'Konzert'],
  };
  static const _moodOptions = ['Entspannt', 'Was los', 'Günstig', 'Neue Leute'];
  static const _withs = [('Allein', DaleIcons.alone), ('Zu zweit', DaleIcons.friends), ('Mit Freunden', DaleIcons.groups)];

  /// Kategorien, die die gewählte Lust in der Spot-Auswahl bevorzugt.
  static const _likeCats = {
    'Kaffee': ['cafe'],
    'Brunch': ['cafe', 'food'],
    'Gut essen': ['food'],
    'Draußen': ['outdoor'],
    'Kultur': ['culture'],
    'Drinks': ['bar'],
    'Feiern': ['nightlife', 'bar'],
    'Sport': ['sport'],
  };

  // ------------------------------------------------------------ Zeit

  double get _hours => _range.end - _range.start;

  /// Standard-Zeitraum je "Wann": jetzt bis ~5 Std. später, abends 18–23,
  /// morgen 10–18, Wochenende 11–19.
  RangeValues _defaultRange(String when) {
    switch (when) {
      case 'Heute Abend':
        final now = context.store.now;
        final from = now.hour >= 18 ? _nextHalf(now) : 18.0;
        return RangeValues(from, (from + 5).clamp(from + 1, 26.0));
      case 'Morgen':
        return const RangeValues(10, 18);
      case 'Wochenende':
        return const RangeValues(11, 19);
      default:
        final now = context.store.now;
        final from = now.hour < 7 ? 10.0 : _nextHalf(now);
        return RangeValues(from.clamp(7.0, 25.0), (from + 5).clamp(from + 1, 26.0));
    }
  }

  static double _nextHalf(DateTime t) => t.hour + (t.minute < 30 ? 0.5 : 1.0);

  static String _hhmm(double h) {
    final hh = h.floor() % 24, mm = ((h - h.floor()) * 60).round();
    return '${hh.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
  }

  static String _dur(double h) => h == h.roundToDouble() ? '${h.round()} Std.' : '${h.toStringAsFixed(1).replaceAll('.', ',')} Std.';

  // ------------------------------------------------------------ Umkreis

  /// Umkreis aus Fortbewegung und Dauer (Belal 15.12.).
  double get _km => switch (_mode) {
        'Auto' => 15,
        'Rad' => 5,
        _ => _hours <= 2.5 ? 1 : 2,
      };

  String get _modeHint => switch (_mode) {
        'Auto' => 'Mit dem Auto: ganze Stadt, Orte bis 15 km.',
        'Rad' => 'Mit dem Rad: Orte bis 5 km, kurze Fahrten zwischen den Stopps.',
        _ => 'Zu Fuß: Orte bis ${_km.round()} km, höchstens 15 Min. zwischen zwei Stopps.',
      };

  // ------------------------------------------------------------ Schlau vorsortieren

  /// Lust-Chips nach Tageszeit und Wetter sortiert: abends Drinks/Essen/
  /// Feiern zuerst, morgens Kaffee/Brunch, bei Regen Kultur statt Draußen.
  List<(String, IconData)> get _sortedLikes {
    final from = _range.start;
    final w = context.store.weather;
    double score(String l) {
      var s = 0.0;
      if (from < 11.5) s += const {'Kaffee': 3, 'Brunch': 3, 'Draußen': 1}[l] ?? 0;
      if (from >= 11.5 && from < 17) s += const {'Gut essen': 3, 'Kaffee': 2, 'Draußen': 2, 'Kultur': 1}[l] ?? 0;
      if (from >= 17) s += const {'Gut essen': 3, 'Drinks': 3, 'Feiern': 2}[l] ?? 0;
      if (w != null && w.inside) s += const {'Kultur': 2, 'Draußen': -3, 'Shoppen': 1}[l] ?? 0;
      if (w != null && w.nice) s += const {'Draußen': 2}[l] ?? 0;
      return s;
    }

    final list = [..._likeOptions];
    list.sort((a, b) => score(b.$1).compareTo(score(a.$1)));
    return list;
  }

  // "den Vormittag" statt "Morgen": das las sich neben dem Knopf "Morgen" wie der nächste Tag.
  String get _sortedFor => _range.start < 11.5 ? 'den Vormittag' : _range.start < 17 ? 'den Mittag' : 'den Abend';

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

  String get _day => switch (_when) { 'Morgen' => 'morgen', 'Wochenende' => 'am Samstag', _ => 'heute' };

  String _prompt() {
    final from = _hhmm(_range.start), to = _hhmm(_range.end);
    final stops = (_hours / 1.5).round().clamp(2, 7);
    String fine(String like) {
      final opts = _fineOptions[like] ?? const [];
      final yes = [for (final o in opts) if (_fine['$like/$o'] == 1) o];
      final no = [for (final o in opts) if (_fine['$like/$o'] == -1) o];
      return [
        if (yes.isNotEmpty) 'gern: ${yes.join(', ')}',
        if (no.isNotEmpty) 'lieber nicht: ${no.join(', ')}',
      ].join('; ');
    }

    return [
      'Zeitraum: $_day von $from bis $to Uhr (${_dur(_hours)}).',
      'Unterwegs: $_mode${_mode == 'Zu Fuß' ? ' (kurze Wege, höchstens 15 Min. zwischen Stopps)' : ''}.',
      if (_likes.isNotEmpty)
        'Lust auf: ${_likes.map((l) {
          final f = fine(l);
          return f.isEmpty ? l : '$l ($f)';
        }).join(', ')}.',
      if (_moods.isNotEmpty) 'Stimmung: ${_moods.join(', ')}.',
      'Mit wem: $_with.',
      if (_text.text.trim().isNotEmpty) 'Wunsch: ${_text.text.trim()}.',
      if (_likes.length > 1) 'Jede genannte Lust mindestens einmal einplanen, jeweils zur passenden Tageszeit.',
      'Etwa $stops Stopps. Erster Stopp um $from, letzter endet spätestens $to, realistische Uhrzeiten in 30-Minuten-Schritten mit Zeit für Wege.',
      'Genauere Wünsche (gern / lieber nicht) nur an Name und Art des Orts erkennen; passt kein Ort sicher, nimm einen gut bewerteten, der nicht widerspricht.',
    ].join(' ');
  }

  /// Tag des Plans (für Öffnungszeiten): heute, morgen oder der nächste Samstag.
  DateTime get _planDay {
    final now = context.store.now;
    return switch (_when) {
      'Morgen' => now.add(const Duration(days: 1)),
      'Wochenende' => now.add(Duration(days: (DateTime.saturday - now.weekday) % 7)),
      _ => now,
    };
  }

  /// Weg zum Stopp passend zum Verkehrsmittel (Belal 16.12.: "29 Min. zu
  /// Fuß", obwohl Rad gewählt): erster Stopp von dir aus, sonst vom letzten.
  String _legText(TripPlan plan, int i, LoclSpot spot) {
    final key = switch (_mode) { 'Rad' => 'bike', 'Auto' => 'car', _ => 'walk' };
    if (i == 0) {
      final t = reachTextFor(spot.distanceKm, key);
      return t.isEmpty ? '' : '$t von dir';
    }
    final prev = context.store.spot(plan.stops[i - 1].spotId ?? '');
    if (prev?.lat == null || spot.lat == null) return '';
    final km = kmBetween(prev!.lat!, prev.lng!, spot.lat!, spot.lng!);
    return '${reachTextFor(km, key)} vom letzten Stopp';
  }

  /// Kategorien, die der Plan bevorzugt (aus der gewählten Lust).
  Set<String> get _focus => {for (final l in _likes) ...?_likeCats[l]};

  Future<void> _run() async {
    FocusScope.of(context).unfocus();
    setState(() => _phase = _Phase.loading);
    final prompt = widget.prompt != null && _plan == null && _likes.isEmpty ? widget.prompt!.trim() : _prompt();
    try {
      final plan = await context.store.planTrip(prompt,
          km: _km, focus: _focus, from: _range.start, to: _range.end, likes: [..._likes], fine: Map.of(_fine), mode: _mode, day: _planDay);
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

  Widget _section(String title, {String? note}) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 22, 0, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(title, style: LoclType.heading.copyWith(fontSize: 18))),
          if (note != null) Text(note, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  BoxDecoration get _cardBox =>
      BoxDecoration(color: LoclColors.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: LoclColors.line));

  /// Von–bis mit Schieber plus Schnellwahl (Belal 15.12.).
  Widget _timeCard() {
    final quick = [
      ('2 Std.', () => RangeValues(_range.start, (_range.start + 2).clamp(0, 26).toDouble())),
      ('4 Std.', () => RangeValues(_range.start, (_range.start + 4).clamp(0, 26).toDouble())),
      ('Bis abends', () => RangeValues(_range.start, _range.start < 19 ? 20 : (_range.start + 2).clamp(0, 26).toDouble())),
      ('Open End', () => RangeValues(_range.start, 26)),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: _cardBox,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${_hhmm(_range.start)} – ${_range.end >= 26 ? 'open end' : _hhmm(_range.end)}',
                style: LoclType.heading.copyWith(fontSize: 22)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: LoclColors.pink.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
            child: Text(_dur(_hours), style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: LoclColors.pink)),
          ),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: LoclColors.pink,
            inactiveTrackColor: LoclColors.lilac,
            thumbColor: LoclColors.pureWhite,
            overlayColor: LoclColors.pink.withValues(alpha: 0.12),
            trackHeight: 5,
            rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 11, elevation: 2),
            showValueIndicator: ShowValueIndicator.never,
          ),
          child: RangeSlider(
            values: _range,
            min: 7,
            max: 26,
            divisions: 38,
            semanticFormatterCallback: (v) => _hhmm(v),
            onChanged: (v) {
              if (v.end - v.start < 1) return;
              setState(() => _range = v);
            },
          ),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (l, f) in quick)
            _Chip(label: l, small: true, selected: _range == f(), onTap: () => setState(() => _range = f())),
        ]),
      ]),
    );
  }

  Widget _modeBar() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (final (l, i) in _modes)
            Expanded(
              child: Semantics(
                button: true,
                selected: _mode == l,
                label: l,
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => setState(() => _mode = l),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 40,
                    decoration: BoxDecoration(
                      color: _mode == l ? LoclColors.card : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: _mode == l && !LoclColors.dark ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))] : null,
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      DaleIcon(i, size: 18, color: LoclColors.ink),
                      const SizedBox(width: 6),
                      Text(l, style: LoclType.textStrong.copyWith(fontSize: 14)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );

  /// Was genau? Einmal tippen = will ich, zweimal = lieber nicht, dreimal = egal.
  Widget _fineCard(String like) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: _cardBox,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${like.toUpperCase()} · WAS GENAU?',
              style: LoclType.meta.copyWith(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
          const SizedBox(height: 8),
          Wrap(spacing: 7, runSpacing: 7, children: [
            for (final o in _fineOptions[like]!)
              _Chip(
                label: o,
                small: true,
                selected: _fine['$like/$o'] == 1,
                excluded: _fine['$like/$o'] == -1,
                onTap: () => setState(() {
                  final k = '$like/$o';
                  final v = _fine[k] ?? 0;
                  if (v == 0) {
                    _fine[k] = 1;
                  } else if (v == 1) {
                    _fine[k] = -1;
                  } else {
                    _fine.remove(k);
                  }
                }),
              ),
          ]),
          const SizedBox(height: 8),
          Text('Einmal tippen = will ich · zweimal = lieber nicht', style: LoclType.meta.copyWith(fontSize: 11.5)),
        ]),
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
            Text('Tipp nur an, was du ändern willst. dale plant dir den Tag mit gut bewerteten Spots.',
                style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.grey)),
            _section('Wann?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (l, i) in _whens)
                _Chip(label: l, icon: i, selected: _when == l, onTap: () => setState(() {
                      _when = l;
                      _range = _defaultRange(l);
                    })),
            ]),
            const SizedBox(height: 10),
            _timeCard(),
            _section('Wie unterwegs?', note: 'bestimmt den Umkreis'),
            _modeBar(),
            const SizedBox(height: 8),
            Text(_modeHint, style: LoclType.meta.copyWith(fontSize: 13)),
            _section('Worauf hast du Lust?', note: 'vorsortiert für $_sortedFor'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (l, i) in _sortedLikes)
                _Chip(
                  label: l,
                  icon: i,
                  selected: _likes.contains(l),
                  onTap: () => setState(() => _likes.contains(l) ? _likes.remove(l) : _likes.add(l)),
                ),
            ]),
            for (final (l, _) in _sortedLikes)
              if (_likes.contains(l) && _fineOptions[l] != null) _fineCard(l),
            _section('Stimmung'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in _moodOptions)
                _Chip(
                  label: m,
                  small: true,
                  selected: _moods.contains(m),
                  onTap: () => setState(() => _moods.contains(m) ? _moods.remove(m) : _moods.add(m)),
                ),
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
              for (final t in ['${_hhmm(_range.start)}–${_range.end >= 26 ? 'open end' : _hhmm(_range.end)}', ..._likes, _mode, _with])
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
                      if (spot != null && _plan != null && _legText(_plan!, i, spot).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(_legText(_plan!, i, spot), style: LoclType.meta.copyWith(fontSize: 12)),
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

/// Auswahl-Chip mit Symbol wie die Filter im Home. [excluded]: rot
/// durchgestrichen für "lieber nicht".
class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.icon, required this.selected, required this.onTap, this.small = false, this.excluded = false});
  final String label;
  final IconData? icon;
  final bool selected;
  final bool excluded;
  final bool small;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : excluded ? LoclColors.pink : LoclColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: excluded ? '$label, lieber nicht' : label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: small ? 34 : 42,
          padding: EdgeInsets.fromLTRB(icon == null ? 13 : 10, 0, small ? 12 : 14, 0),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF111111) : LoclColors.white,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: selected ? const Color(0xFF111111) : excluded ? LoclColors.pink : LoclColors.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[DaleIcon(icon!, size: 20, color: fg), const SizedBox(width: 6)],
            Text(label,
                style: LoclType.textStrong.copyWith(
                  fontSize: small ? 13 : 14,
                  color: fg,
                  decoration: excluded ? TextDecoration.lineThrough : null,
                  decorationColor: LoclColors.pink,
                )),
          ]),
        ),
      ),
    );
  }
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
