import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../widgets/common.dart';

/// Onboarding Schritt 2 (Belal 16.12.): je Kategorie ein paar echte Münchner
/// Top Spots zum Antippen ("War ich schon" / "Will ich hin"). Das füllt die
/// Lieblingsspots im Profil und hilft bei den People-Vorschlägen.
class FavSpotsScreen extends StatefulWidget {
  const FavSpotsScreen({super.key, required this.onDone, this.onBack});
  final VoidCallback onDone;
  final VoidCallback? onBack;

  @override
  State<FavSpotsScreen> createState() => _FavSpotsScreenState();
}

class _FavSpotsScreenState extends State<FavSpotsScreen> {
  bool _loading = true;

  static const _order = ['cafe', 'food', 'bar', 'nightlife', 'outdoor', 'culture', 'sport'];
  static String _label(String c) => switch (c) {
        'cafe' => 'Cafés',
        'food' => 'Essen',
        'bar' => 'Bars',
        'nightlife' => 'Nachtleben',
        'outdoor' => 'Parks & Natur',
        'culture' => 'Museen & Kultur',
        'sport' => 'Sport',
        _ => 'Spots',
      };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      await Future.wait([store.loadTopSpots(), store.loadFavSpots()]);
      final all = store.topSpotsByCategory().values.expand((x) => x).toList();
      if (all.isNotEmpty) await store.ensureCovers(all).timeout(const Duration(seconds: 4), onTimeout: () {});
    } catch (_) {}
    if (!mounted) return;
    // Nichts zu zeigen (z. B. ohne Netz): Schritt überspringen.
    if (context.store.topSpotsByCategory().isEmpty) return widget.onDone();
    setState(() => _loading = false);
  }

  Future<void> _tap(LoclSpot s) async {
    try {
      await context.store.cycleFavSpot(s.id);
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final groups = store.topSpotsByCategory();
    final n = store.favSpots.length;
    final bg = Theme.of(context).scaffoldBackgroundColor;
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
              const SizedBox(height: 18),
              Text('Deine Lieblingsspots', style: LoclType.title),
              const SizedBox(height: 10),
              Text('Tipp an, wo du schon warst. Nochmal tippen heißt "Will ich hin". So findest du Leute, die die gleichen Orte mögen.',
                  style: LoclType.text.copyWith(color: LoclColors.grey)),
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: LoclColors.pink))
                : ScrollFade(
                    color: bg,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
                      children: [
                        for (final c in [..._order.where(groups.containsKey), ...groups.keys.where((k) => !_order.contains(k))]) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 10),
                            child: Text(_label(c), style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.grey)),
                          ),
                          GridView.count(
                            crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.45,
                            children: [for (final s in groups[c]!) _FavTile(spot: s, kind: store.favSpots[s.id], onTap: () => _tap(s))],
                          ),
                          const SizedBox(height: 14),
                        ],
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
            border: Border.all(color: on ? LoclColors.pink : Colors.transparent, width: 3),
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
                    decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(999)),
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
