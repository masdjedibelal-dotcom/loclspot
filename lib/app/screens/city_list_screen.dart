import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/common.dart';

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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = context.store;
      store.ensureInfo(store.cityList(widget.category, n: 20, maxKm: widget.maxKm));
      store.ensureCovers(store.cityList(widget.category, n: 20, maxKm: widget.maxKm));
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final spots = store.cityList(widget.category, n: 20, maxKm: widget.maxKm).where((s) => s.hasName).toList();
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          const Align(alignment: Alignment.centerLeft, child: BackButtonRound()),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(26)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('STADT-LISTE', style: LoclType.label.copyWith(color: LoclColors.onColor(widget.color))),
              const SizedBox(height: 6),
              Text(widget.title, style: LoclType.title.copyWith(fontSize: 30, color: LoclColors.onColor(widget.color))),
              const SizedBox(height: 4),
              Text('Automatisch nach dem dale-Ranking: wo am meisten los ist und was Leute mögen.',
                  style: LoclType.meta.copyWith(color: LoclColors.onColor(widget.color), fontSize: 13)),
            ]),
          ),
          const SizedBox(height: 14),
          if (spots.isEmpty)
            Padding(padding: const EdgeInsets.all(20), child: Text('Lädt …', style: LoclType.meta))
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
                      decoration: BoxDecoration(color: spots[i].mood.color, borderRadius: BorderRadius.circular(16)),
                      child: store.coverFor(spots[i]) != null
                          ? Image.network(store.coverFor(spots[i])!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                          : null,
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
    );
  }
}
