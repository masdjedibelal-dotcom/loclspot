import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/spot_map.dart' show categoryIcon;
import 'all_lists_screen.dart' show ReachSelect;

/// Automatische Stadt-Liste, z. B. "Top Kaffee in deiner Stadt".
class CityListScreen extends StatefulWidget {
  const CityListScreen({super.key, required this.title, required this.category, required this.color, this.maxKm = 25});
  final double maxKm;
  final String title;
  final String category;
  final Color color;

  @override
  State<CityListScreen> createState() => _CityListScreenState();
}

class _CityListScreenState extends State<CityListScreen> {
  late double _maxKm = widget.maxKm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  /// Feste Reihenfolge: erst alles laden (Name, Bewertung, Bilder), dann
  /// einmal sortieren. So springt nichts, wenn man einen Eintrag antippt.
  List<String>? _order;
  int _run = 0;

  Future<void> _load() async {
    final store = context.store;
    final run = ++_run;
    setState(() => _order = null);
    // Breiter Kandidatenkreis, damit gute Orte nicht fehlen, nur weil ihre
    // Bewertung noch nicht geladen war.
    // Größere Reichweite: Orte bis dorthin aus der Datenbank holen.
    if (_maxKm > 2) await store.loadArea(_maxKm);
    if (!mounted || run != _run) return;
    await store.loadTopList(widget.category, _maxKm);
    if (!mounted || run != _run) return;
    final cand = store.cityList(widget.category, n: 60, maxKm: _maxKm);
    await store.ensureInfo(cand);
    if (!mounted || run != _run) return;
    final top = store.cityList(widget.category, n: 10, maxKm: _maxKm).where((s) => s.hasName).toList();
    await Future.wait([
      for (var i = 0; i < top.length; i += 12) store.ensureCovers(top.sublist(i, i + 12 > top.length ? top.length : i + 12)),
    ]);
    if (!mounted || run != _run) return;
    setState(() => _order = [for (final s in top) s.id]);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final spots = [for (final id in _order ?? const <String>[]) if (store.spot(id) case final s?) s];
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          // Kopf wie die Listen-Kacheln (Belal 13.12.): Foto des besten Orts,
          // Titel weiß darauf, Zurück oben links; darunter der Umschalter.
          ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: SizedBox(
              height: 190,
              child: Stack(fit: StackFit.expand, children: [
                Container(color: widget.color, alignment: const Alignment(0.85, 0), child: DaleIcon(categoryIcon(widget.category), size: 90, color: Colors.black.withValues(alpha: 0.12))),
                if (spots.isNotEmpty && store.coverFor(spots.first) != null)
                  NetImage(store.coverFor(spots.first)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33000000), Color(0x00000000), Color(0xB0000000)], stops: [0, 0.35, 1]),
                  ),
                ),
                const Positioned(left: 10, top: 10, child: BackButtonRound(glass: true)),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 16,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Text(widget.title.replaceAll(' in der Nähe', ''),
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.title.copyWith(fontSize: 28, color: Colors.white)),
                    ),
                    DaleIcon(categoryIcon(widget.category), color: Colors.white, size: 22),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: ReachSelect(
              km: _maxKm,
              onChanged: (v) {
                setState(() => _maxKm = v);
                _load();
              },
            ),
          ),
          const SizedBox(height: 14),
          if (_order == null)
            const SkeletonList(square: true, count: 6)
          else if (spots.isEmpty)
            const EmptyCenter('Noch keine Orte in dieser Liste')
          else
            for (var i = 0; i < spots.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftCard(
                  padding: const EdgeInsets.all(10),
                  onTap: () => LoclRoutes.spot(context, spots[i]),
                  child: Row(children: [
                    SizedBox(width: 30, child: Text('${i + 1}', style: LoclType.heading.copyWith(fontSize: 18, color: LoclColors.pink))),
                    Container(
                      width: 56, height: 56, clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: spotTileColor, borderRadius: BorderRadius.circular(16)),
                      child: store.coverFor(spots[i]) != null
                          ? NetImage(store.coverFor(spots[i])!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => DaleIcon(categoryIcon(spots[i].category), color: LoclColors.grey))
                          : DaleIcon(categoryIcon(spots[i].category), color: LoclColors.grey),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(spots[i].name, style: LoclType.card.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text([spots[i].categoryLabel, if (spots[i].distanceText.isNotEmpty) spots[i].distanceText].join(' · '), style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
          const GoogleAttribution(),
        ]),
        ),
      ),
    );
  }
}
