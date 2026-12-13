import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/spot_map.dart' show categoryIcon;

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
    final cand = store.cityList(widget.category, n: 60, maxKm: _maxKm);
    await store.ensureInfo(cand);
    if (!mounted || run != _run) return;
    final top = store.cityList(widget.category, n: 20, maxKm: _maxKm).where((s) => s.hasName).toList();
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
          const Align(alignment: Alignment.centerLeft, child: BackButtonRound()),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(26)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('STADT-LISTE', style: LoclType.label.copyWith(color: LoclColors.onColor(widget.color))),
              const SizedBox(height: 6),
              Text(widget.title.replaceAll(' in der Nähe', ''), style: LoclType.title.copyWith(fontSize: 30, color: LoclColors.onColor(widget.color))),
            ]),
          ),
          const SizedBox(height: 12),
          // Umschalter direkt an der Liste: Umgebung (4 km) oder ganze Stadt.
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(999)),
            child: Row(children: [
              for (final (label, km) in const [('In deiner Umgebung', 4.0), ('Ganze Stadt', 25.0)])
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _maxKm = km);
                      _load();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _maxKm == km ? LoclColors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: _maxKm == km ? const [BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 2))] : null,
                      ),
                      child: Text(label, style: LoclType.textStrong.copyWith(fontSize: 14, color: _maxKm == km ? LoclColors.ink : LoclColors.ink.withValues(alpha: 0.55))),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 14),
          if (_order == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: LoclColors.pink)))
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
                          ? NetImage(store.coverFor(spots[i])!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(categoryIcon(spots[i].category), color: LoclColors.grey))
                          : Icon(categoryIcon(spots[i].category), color: LoclColors.grey),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(spots[i].name, style: LoclType.card.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(spots[i].meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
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
