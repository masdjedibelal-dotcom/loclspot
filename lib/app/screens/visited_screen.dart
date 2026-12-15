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

  /// 15.12.: bis 500 Orte. Vorher wurden Infos für alle angefragt (ensureInfo
  /// nimmt aber nur 30), der Rest fiel ohne Namen raus. Jetzt in 30er-Schritten
  /// beim Scrollen.
  static const _step = 30;
  List<(String, DateTime)> _rows = [];
  Map<String, LoclSpot> _byId = {};
  int _done = 0;
  bool _stepBusy = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final run = ++_run;
    setState(() {
      _loading = true;
      _items = [];
      _done = 0;
    });
    final store = context.store;
    try {
      final rows = _saved ? await store.api.mySaves() : await store.api.myVisits();
      final spots = await store.fetchSpots([for (final r in rows) r.$1]);
      if (!mounted || run != _run) return;
      _rows = rows;
      _byId = {for (final s in spots) s.id: s};
      await _nextStep(run);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted && run == _run) setState(() => _loading = false);
    }
  }

  bool get _hasMore => _done < _rows.length;

  Future<void> _nextStep([int? run]) async {
    run ??= _run;
    if (_stepBusy || !_hasMore) return;
    _stepBusy = true;
    final store = context.store;
    try {
      final slice = _rows.sublist(_done, (_done + _step).clamp(0, _rows.length));
      final spots = [for (final r in slice) if (_byId[r.$1] case final s?) s];
      await store.ensureInfo(spots, max: _step);
      if (!mounted || run != _run) return;
      setState(() {
        _done += slice.length;
        _items = [..._items, for (final r in slice) if (_byId[r.$1]?.hasName == true) (_byId[r.$1]!, r.$2)];
      });
      await store.ensureCovers(spots);
      if (mounted) setState(() {});
    } catch (_) {
      // Beim nächsten Scrollen nochmal.
    } finally {
      _stepBusy = false;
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
    // Flach für den Builder: Monats-Kopf (Name, Anzahl) oder Ort.
    final entries = <(String?, int, (LoclSpot, DateTime)?)>[
      for (final g in groups.entries) ...[
        (g.key, g.value.length, null),
        for (final it in g.value) (null, 0, it),
      ],
    ];
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Meine Spots'),
      // 15.12.: Zeilen erst bauen, wenn sie ins Bild kommen; am Ende die nächsten 30.
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        itemCount: 1 + entries.length + (_hasMore && !_loading ? 1 : 0),
        itemBuilder: (context, k) {
          if (k == 0) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                const SkeletonList(square: true)
              else if (shown.isEmpty)
                EmptyCenter(_saved ? 'Noch nichts gespeichert' : 'Noch keine Spots besucht'),
            ]);
          }
          if (k > entries.length) {
            WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _nextStep(); });
            return const Padding(padding: EdgeInsets.all(20), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))));
          }
          final e = entries[k - 1];
          if (k > entries.length - 8) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _nextStep(); });
          if (e.$1 != null) {
            final g = (key: e.$1!, n: e.$2);
            return Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
            child: Row(children: [
              Text(g.key, style: LoclType.heading.copyWith(fontSize: 18)),
              const SizedBox(width: 8),
              Text('${g.n}', style: LoclType.meta),
            ]),
          );
          }
          final (s, d) = e.$3!;
          return IntrinsicHeight(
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
                          decoration: BoxDecoration(color: spotTileColor, borderRadius: BorderRadius.circular(14)),
                          child: store.coverFor(s) == null ? null : NetImage(store.coverFor(s)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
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
            );
        },
      ),
    );
  }
}
