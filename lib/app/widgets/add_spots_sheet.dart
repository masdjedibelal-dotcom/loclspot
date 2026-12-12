import 'dart:async';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import 'common.dart';

/// Höchstens so viele Spots pro Liste (prüft auch die Datenbank).
const kMaxListSpots = 50;

/// "+ Spot" in einer eigenen Liste: oben Suche über alle Orte, darunter
/// Vorschläge aus "Gespeichert" und "War hier". Antippen fügt sofort hinzu.
/// Gibt zurück, ob sich etwas geändert hat.
Future<bool> addSpotsToList(BuildContext context, LoclList list) async {
  final changed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: LoclColors.white,
    builder: (_) => _AddSpotsSheet(list: list),
  );
  return changed ?? false;
}

class _AddSpotsSheet extends StatefulWidget {
  const _AddSpotsSheet({required this.list});
  final LoclList list;
  @override
  State<_AddSpotsSheet> createState() => _AddSpotsSheetState();
}

class _AddSpotsSheetState extends State<_AddSpotsSheet> {
  final _search = TextEditingController();
  late final Set<String> _inList = widget.list.spotIds.toSet();
  final _busy = <String>{};
  bool _changed = false;
  String _tab = 'saved';
  List<LoclSpot> _saved = [];
  List<LoclSpot> _visited = [];
  List<LoclSpot>? _results;
  bool _searching = false;
  bool _loading = true;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      final visitedIds = store.userId == null ? <String>[] : await store.api.visitedSpotIds(store.userId!);
      final saved = await store.fetchSpots(store.saved.toList());
      final visited = await store.fetchSpots(visitedIds.take(60).toList());
      final all = [...saved, ...visited];
      await store.ensureInfo(all);
      if (!mounted) return;
      setState(() {
        _saved = saved.where((s) => s.hasName).toList();
        _visited = visited.where((s) => s.hasName).toList();
        if (_saved.isEmpty && _visited.isNotEmpty) _tab = 'visited';
        _loading = false;
      });
      unawaited(store.ensureCovers(all.take(30).toList()).then((_) {
        if (mounted) setState(() {});
      }));
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _query(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _results = null;
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final store = context.store;
      try {
        final r = await store.search(q.trim());
        if (!mounted) return;
        setState(() {
          _results = r.where((s) => s.hasName).toList();
          _searching = false;
        });
        unawaited(store.ensureCovers(r.take(20).toList()).then((_) {
          if (mounted) setState(() {});
        }));
      } catch (_) {
        if (mounted) {
          setState(() {
            _results = [];
            _searching = false;
          });
          showLoclSnack(context, 'Suche klappt gerade nicht. Versuch es gleich nochmal.');
        }
      }
    });
  }

  Future<void> _toggle(LoclSpot s) async {
    if (_busy.contains(s.id)) return;
    final api = context.store.api;
    final inList = _inList.contains(s.id);
    if (!inList && _inList.length >= kMaxListSpots) {
      showLoclSnack(context, 'Höchstens $kMaxListSpots Spots pro Liste.');
      return;
    }
    setState(() => _busy.add(s.id));
    try {
      inList ? await api.removeFromList(widget.list.id, s.id) : await api.addToList(widget.list.id, s.id);
      _changed = true;
      setState(() => inList ? _inList.remove(s.id) : _inList.add(s.id));
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    } finally {
      if (mounted) setState(() => _busy.remove(s.id));
    }
  }

  Widget _row(LoclSpot s) {
    final store = context.store;
    final cover = store.coverFor(s);
    final added = _inList.contains(s.id);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => _toggle(s),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 48, height: 48,
          child: cover != null
              ? Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: s.mood.color))
              : Container(color: s.mood.color),
        ),
      ),
      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
      subtitle: Text(s.meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
      trailing: _busy.contains(s.id)
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: LoclColors.pink))
          : Icon(added ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded, color: added ? LoclColors.pink : LoclColors.grey, size: 26),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final suggestions = _tab == 'saved' ? _saved : _visited;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          child: SizedBox(
            height: h * 0.82,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text('Spots hinzufügen', style: LoclType.pageTitle)),
                  Text('${_inList.length}/$kMaxListSpots', style: LoclType.meta),
                ]),
                const SizedBox(height: 10),
                TextField(
                  controller: _search,
                  onChanged: _query,
                  textInputAction: TextInputAction.search,
                  decoration: loclInput('Ort suchen', hint: 'Name, Straße oder Kategorie')
                      .copyWith(prefixIcon: const Icon(Icons.search_rounded)),
                ),
                const SizedBox(height: 10),
                if (_results == null && !_searching)
                  Row(children: [
                    LoclChip(label: 'Gespeichert · ${_saved.length}', height: 34, selected: _tab == 'saved', onTap: () => setState(() => _tab = 'saved')),
                    const SizedBox(width: 8),
                    LoclChip(label: 'War hier · ${_visited.length}', height: 34, selected: _tab == 'visited', onTap: () => setState(() => _tab = 'visited')),
                  ]),
                const SizedBox(height: 4),
                Expanded(
                  child: _searching || (_loading && _results == null)
                      ? const Center(child: CircularProgressIndicator(color: LoclColors.pink))
                      : ListView(children: [
                          if (_results != null) ...[
                            for (final s in _results!) _row(s),
                            if (_results!.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text('Nichts gefunden. Probier einen anderen Namen.', textAlign: TextAlign.center, style: LoclType.meta),
                              ),
                          ] else ...[
                            for (final s in suggestions) _row(s),
                            if (suggestions.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                    _tab == 'saved'
                                        ? 'Noch nichts gespeichert. Such oben nach einem Ort.'
                                        : 'Hier erscheinen Spots, an denen du warst. Such oben nach einem Ort.',
                                    textAlign: TextAlign.center,
                                    style: LoclType.meta),
                              ),
                          ],
                          const GoogleAttribution(),
                        ]),
                ),
                LoclButton(label: 'Fertig', onPressed: () => Navigator.pop(context, _changed)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
