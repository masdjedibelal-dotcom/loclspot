import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/common.dart';

const _months = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

/// Alle Orte, an denen ich war (oder die ich gespeichert habe), als Zeitachse
/// nach Monat und Jahr, mit Filter nach Kategorie.
class VisitedScreen extends StatefulWidget {
  const VisitedScreen({super.key, this.saved = false});
  final bool saved;
  @override
  State<VisitedScreen> createState() => _VisitedScreenState();
}

class _VisitedScreenState extends State<VisitedScreen> {
  late bool _saved = widget.saved;
  List<(LoclSpot, DateTime)> _items = [];
  String _cat = 'Alle';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final store = context.store;
    try {
      final rows = _saved ? await store.api.mySaves() : await store.api.myVisits();
      final spots = await store.fetchSpots([for (final r in rows) r.$1]);
      await store.ensureInfo(spots);
      final byId = {for (final s in spots) s.id: s};
      final items = [for (final r in rows) if (byId[r.$1]?.hasName == true) (byId[r.$1]!, r.$2)];
      if (mounted) setState(() => _items = items);
      await store.ensureCovers(spots);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Laden hat nicht geklappt.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final cats = {for (final (s, _) in _items) s.categoryLabel}.toList()..sort();
    final shown = [for (final it in _items) if (_cat == 'Alle' || it.$1.categoryLabel == _cat) it];
    // Gruppieren nach Monat/Jahr.
    final groups = <String, List<(LoclSpot, DateTime)>>{};
    for (final it in shown) {
      final d = it.$2;
      final key = d.year == DateTime.now().year ? _months[d.month - 1] : '${_months[d.month - 1]} ${d.year}';
      (groups[key] ??= []).add(it);
    }
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Meine Orte'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            LoclChip(label: 'Besucht', height: 36, selected: !_saved, onTap: () {
              if (_saved) {
                setState(() { _saved = false; _cat = 'Alle'; });
                _load();
              }
            }),
            const SizedBox(width: 6),
            LoclChip(label: 'Gespeichert', height: 36, selected: _saved, onTap: () {
              if (!_saved) {
                setState(() { _saved = true; _cat = 'Alle'; });
                _load();
              }
            }),
            if (cats.length > 1) ...[
              Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 10), color: LoclColors.line),
              for (final c in ['Alle', ...cats])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: LoclChip(label: c, height: 36, selected: _cat == c, color: LoclColors.ink, onTap: () => setState(() => _cat = c)),
                ),
            ],
          ]),
        ),
        const SizedBox(height: 10),
        if (_loading && _items.isEmpty)
          const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: LoclColors.pink)))
        else if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(30),
            child: Text(_saved ? 'Noch nichts gespeichert.' : 'Check an Spots ein oder poste einen Moment vor Ort, dann füllt sich deine Zeitachse.',
                textAlign: TextAlign.center, style: LoclType.text.copyWith(color: LoclColors.grey)),
          ),
        for (final g in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
            child: Row(children: [
              Text(g.key, style: LoclType.heading.copyWith(fontSize: 18)),
              const SizedBox(width: 8),
              Text('${g.value.length}', style: LoclType.meta),
            ]),
          ),
          for (final (s, d) in g.value)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Zeitachse
                SizedBox(
                  width: 22,
                  child: Column(children: [
                    Container(width: 9, height: 9, margin: const EdgeInsets.only(top: 22), decoration: BoxDecoration(color: LoclColors.ink, shape: BoxShape.circle)),
                    Expanded(child: Container(width: 1.5, color: LoclColors.line)),
                  ]),
                ),
                Expanded(
                  child: Pressable(
                    onTap: () => LoclRoutes.spot(context, s),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Container(
                          width: 56, height: 56, clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(color: s.mood.color, borderRadius: BorderRadius.circular(14)),
                          child: store.coverFor(s) == null ? null : Image.network(store.coverFor(s)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
                            Text('${s.categoryLabel} · ${d.day}.${d.month}.', style: LoclType.meta),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: LoclColors.grey),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
        ],
      ]),
    );
  }
}
