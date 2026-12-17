import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import '../data/taste.dart';
import '../widgets/common.dart';
import '../widgets/event_kinds.dart';

/// "War ich schon" und "Will ich hin" in zwei klar verschiedenen Farben (Belal 16.12.).
Color favColor(String? kind) => kind == 'want' ? LoclColors.violet : LoclColors.pink;

/// Onboarding Schritt 2 (Belal 16.12.): echte Münchner Spots nach feinen Arten
/// (Museen, Seen & Isar, Biergärten …), bei Essen erst die Küche, am Ende die
/// Event-Arten. Füllt die Lieblingsspots, passt Gruppen und Events an.
class FavSpotsScreen extends StatefulWidget {
  const FavSpotsScreen({super.key, required this.onDone, this.onBack});
  final VoidCallback onDone;
  final VoidCallback? onBack;

  @override
  State<FavSpotsScreen> createState() => _FavSpotsScreenState();
}

class _FavSpotsScreenState extends State<FavSpotsScreen> {
  bool _loading = true;

  /// Belal 17.12.: Auswahl war zu viel (12 Arten × 6 Spots als Raster).
  /// Offen sind nur die Arten zu deinen Interessen aus Schritt 1, je eine
  /// Reihe zum Wischen; alle anderen stehen unten als "Mehr Arten" zum Aufklappen.
  Set<String> _open = {};

  /// Reihenfolge auf der Seite; "essen" steht für den Küchen-Block.
  static const _order = ['cafes', 'bars', 'biergarten', 'essen', 'clubs', 'museen', 'theater', 'kino', 'sehens', 'parks', 'seen', 'baeder', 'klettern'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      await Future.wait([store.loadTasteGroups(), store.loadFavSpots()]);
      // Fotos erst für die festen Abschnitte; Küchen beim Antippen.
      final all = [
        for (final e in store.tasteGroups.entries)
          if (!e.key.startsWith('kueche:') || store.cuisinesLiked.contains(e.key.substring(7))) ...e.value,
      ];
      if (all.isNotEmpty) await store.ensureCovers(all).timeout(const Duration(seconds: 4), onTimeout: () {});
    } catch (_) {}
    if (!mounted) return;
    // Nichts zu zeigen (z. B. ohne Netz): Schritt überspringen.
    if (context.store.tasteGroups.isEmpty) return widget.onDone();
    setState(() {
      _open = _forMe(context.store).toSet();
      _loading = false;
    });
  }

  /// Arten, die zu den Interessen aus Schritt 1 passen (höchstens vier).
  List<String> _forMe(LoclStore store) {
    final mine = store.interests;
    bool has(String k) => k == 'essen'
        ? mine.contains('Essen gehen')
        : tasteSections.firstWhere((t) => t.key == k).interests.any(mine.contains);
    final keys = [for (final k in _order) if (_available(store, k) && has(k)) k];
    if (keys.isEmpty) return [for (final k in _order) if (_available(store, k)) k].take(3).toList();
    return keys.take(4).toList();
  }

  bool _available(LoclStore store, String key) => key == 'essen'
      ? cuisines.any((c) => (store.tasteGroups['kueche:${c.$1}'] ?? const []).isNotEmpty)
      : (store.tasteGroups[key] ?? const []).isNotEmpty;

  String _label(String key) => key == 'essen' ? 'Essen' : tasteSections.firstWhere((t) => t.key == key).label;

  Future<void> _tap(LoclSpot s) async {
    try {
      await context.store.cycleFavSpot(s.id);
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  Future<void> _cuisine(String key) async {
    final store = context.store;
    await store.toggleCuisine(key);
    final spots = store.tasteGroups['kueche:$key'] ?? const <LoclSpot>[];
    if (store.cuisinesLiked.contains(key) && spots.isNotEmpty) {
      store.ensureCovers(spots);
    }
  }

  Widget _title(String t, {String? sub}) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: LoclType.textStrong.copyWith(fontSize: 15)),
          if (sub != null) Text(sub, style: LoclType.meta.copyWith(fontSize: 12.5)),
        ]),
      );

  /// Eine Reihe zum Wischen statt Raster: weniger Scrollen, man sieht
  /// sofort, dass es weitergeht.
  Widget _grid(List<LoclSpot> spots) {
    final store = context.store;
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: spots.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => SizedBox(
          width: 158,
          child: _FavTile(spot: spots[i], kind: store.favSpots[spots[i].id], onTap: () => _tap(spots[i])),
        ),
      ),
    );
  }

  /// "Mehr Arten": alle anderen Arten als Chips, Antippen klappt sie auf.
  List<Widget> _more() {
    final store = context.store;
    final rest = [for (final k in _order) if (_available(store, k) && !_open.contains(k)) k];
    if (rest.isEmpty) return const [];
    return [
      _title('Mehr Arten', sub: 'Tipp an, was du noch magst.'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in rest)
          LoclChip(label: '+ ${_label(k)}', height: 40, onTap: () => setState(() => _open = {..._open, k})),
      ]),
      const SizedBox(height: 20),
    ];
  }

  List<Widget> _section(String key) {
    final store = context.store;
    final groups = store.tasteGroups;
    if (key == 'essen') {
      final available = [for (final c in cuisines) if ((groups['kueche:${c.$1}'] ?? const []).isNotEmpty) c];
      if (available.isEmpty) return const [];
      return [
        _title('Essen', sub: 'Welche Küche magst du? Dann zeigen wir dir Lokale dazu.'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in available)
            LoclChip(label: c.$2, height: 40, selected: store.cuisinesLiked.contains(c.$1), onTap: () => _cuisine(c.$1)),
        ]),
        const SizedBox(height: 12),
        for (final c in available)
          if (store.cuisinesLiked.contains(c.$1)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(c.$2, style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.grey)),
            ),
            _grid(groups['kueche:${c.$1}']!),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 8),
      ];
    }
    final spots = groups[key];
    if (spots == null || spots.isEmpty) return const [];
    final label = tasteSections.firstWhere((t) => t.key == key).label;
    return [_title(label), _grid(spots), const SizedBox(height: 16)];
  }

  List<Widget> _events() {
    final store = context.store;
    return [
      const SizedBox(height: 6),
      _title('Welche Events willst du sehen?', sub: 'Tipp weg, was dich nicht interessiert. Das kannst du später in den Einstellungen ändern.'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in EventKind.all)
          if (k != EventKind.sonst)
            LoclChip(
              label: k.label, height: 40, color: k.fg,
              selected: !store.hiddenEventKinds.contains(k.id),
              onTap: () => store.setEventKindHidden(k.id, !store.hiddenEventKinds.contains(k.id)),
            ),
      ]),
      const SizedBox(height: 16),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final n = store.favSpots.length;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    Widget legend(String text, Color c) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(text, style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: LoclColors.ink)),
        ]);
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (widget.onBack != null)
                  RoundIconButton(icon: Icons.arrow_back_ios_new_rounded, label: 'Zurück', onPressed: widget.onBack),
                const SizedBox(width: 12),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: 2 / 3, minHeight: 8, backgroundColor: LoclColors.lilac, color: LoclColors.pink),
                  ),
                ),
                const SizedBox(width: 12),
                Text('2 von 3', style: LoclType.meta.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 14),
              // Belal 17.12.: fest bleiben nur Zurück, Fortschritt und Legende;
              // Überschrift und Erklärtext scrollen mit weg (mehr Platz für Spots).
              Wrap(spacing: 16, runSpacing: 6, children: [legend('✓ War ich schon', favColor('been')), legend('★ Will ich hin', favColor('want'))]),
            ]),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: ScrollFade(
              color: bg,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 36),
                children: [
                  Text('Deine Lieblingsspots', style: LoclType.title.copyWith(fontSize: 38, height: 1.02)),
                  const SizedBox(height: 10),
                  Text('Tipp an, wo du schon warst. Zweimal tippen heißt "Will ich hin". So findest du Leute, die die gleichen Orte mögen.',
                      style: LoclType.text.copyWith(fontSize: 18, height: 1.4, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 18),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Center(child: CircularProgressIndicator(color: LoclColors.pink)),
                    )
                  else ...[for (final k in _order) if (_open.contains(k)) ..._section(k), ..._more(), ..._events()],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: LoclButton(label: n == 0 ? 'Überspringen' : 'Weiter · $n gewählt', expand: true, onPressed: widget.onDone),
          ),
        ]),
      ),
    );
  }
}

class _FavTile extends StatelessWidget {
  const _FavTile({required this.spot, required this.kind, required this.onTap});
  final LoclSpot spot;
  final String? kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final img = context.store.coverFor(spot);
    final on = kind != null;
    final color = favColor(kind);
    return Semantics(
      button: true,
      label: '${spot.name}${kind == 'been' ? ', war ich schon' : kind == 'want' ? ', will ich hin' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? color : Colors.transparent, width: 3),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Stack(fit: StackFit.expand, children: [
              SpotFallback(spot),
              if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (c, e, st) => const SizedBox()),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB0000000)]),
                ),
              ),
              Positioned(
                left: 8, right: 8, bottom: 7,
                child: Text(spot.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
              if (on)
                Positioned(
                  left: 7, top: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
                    child: Text(kind == 'been' ? '✓ War ich schon' : '★ Will ich hin',
                        style: LoclType.meta.copyWith(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
