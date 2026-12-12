import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';

enum _Kind { spots, people, lists, groups }

/// Suche als eigene Seite: Tastatur offen, keine Tab-Leiste.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  _Kind _kind = _Kind.spots;
  bool _busy = false;
  List<LoclSpot> _spots = [];
  List<LoclPerson> _people = [];

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _run);
    setState(() {});
  }

  Future<void> _run() async {
    final q = _q.text.trim();
    if (q.length < 2) {
      setState(() {
        _spots = [];
        _people = [];
      });
      return;
    }
    final store = context.store;
    setState(() => _busy = true);
    try {
      if (_kind == _Kind.spots) {
        final r = await store.search(q);
        if (mounted && _q.text.trim() == q) setState(() => _spots = r);
      } else if (_kind == _Kind.people) {
        final r = await store.api.searchPeople(q);
        if (mounted && _q.text.trim() == q) setState(() => _people = r);
      }
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Suche gerade nicht möglich.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final q = _q.text.trim().toLowerCase();
    final lists = [...store.daleLists, ...store.myLists, ...store.followedLists, ...store.forYouLists]
        .where((l) => q.length >= 2 && l.title.toLowerCase().contains(q))
        .fold<Map<String, LoclList>>({}, (m, l) => m..putIfAbsent(l.id, () => l))
        .values
        .toList();
    final groups = [...store.myGroups, ...store.publicGroups]
        .where((g) => q.length >= 2 && g.name.toLowerCase().contains(q))
        .fold<Map<String, LoclGroup>>({}, (m, g) => m..putIfAbsent(g.id, () => g))
        .values
        .toList();

    final results = <Widget>[
      if (_kind == _Kind.spots)
        for (final s in _spots)
          _Result(
            icon: Icons.place_outlined, color: s.mood.color,
            title: s.name, sub: s.meta,
            onTap: () => LoclRoutes.spot(context, s),
          ),
      if (_kind == _Kind.people)
        for (final p in _people)
          _Result(
            leading: personAvatarOf(p, size: 44),
            title: p.displayName, sub: p.handle,
            onTap: () => LoclRoutes.person(context, p),
          ),
      if (_kind == _Kind.lists)
        for (final l in lists)
          _Result(icon: Icons.format_list_bulleted_rounded, color: l.color, title: l.title,
              sub: 'Liste von ${l.owner.displayName} · ${plural(l.spotIds.length, 'Spot', 'Spots')}', onTap: () => LoclRoutes.list(context, l)),
      if (_kind == _Kind.groups)
        for (final g in groups)
          _Result(icon: Icons.groups_outlined, color: g.color, title: g.name,
              sub: membersText(g.memberCount), onTap: () => LoclRoutes.group(context, g)),
    ];

    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _q,
                  inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: _changed,
                  onSubmitted: (_) => _run(),
                  decoration: InputDecoration(
                    hintText: 'Spots, Leute, Listen, Gruppen',
                    prefixIcon: Icon(Icons.search_rounded, color: LoclColors.ink),
                    filled: true,
                    fillColor: LoclColors.lilac,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: Text('Abbrechen', style: LoclType.textStrong),
              ),
            ]),
          ),
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              children: [
                for (final (k, label) in [(_Kind.spots, 'Spots'), (_Kind.people, 'Leute'), (_Kind.lists, 'Listen'), (_Kind.groups, 'Gruppen')])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LoclChip(
                      label: label, selected: _kind == k,
                      onTap: () {
                        setState(() => _kind = k);
                        _run();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (_busy) LinearProgressIndicator(color: LoclColors.pink, backgroundColor: LoclColors.lilac, minHeight: 2),
          Expanded(
            child: q.length < 2
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _kind == _Kind.people ? 'Suche nach Namen oder @nutzername.' : 'Zum Beispiel „Brunch“, „Biergarten“ oder der Name eines Cafés.',
                      style: LoclType.meta.copyWith(fontSize: 14),
                    ),
                  )
                : results.isEmpty && !_busy
                    ? Padding(padding: const EdgeInsets.all(20), child: Text('Nichts gefunden.', style: LoclType.meta.copyWith(fontSize: 14)))
                    : ListView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        children: [
                          ...results,
                          if (_kind == _Kind.spots && _spots.isNotEmpty)
                            const Padding(padding: EdgeInsets.only(top: 8), child: GoogleAttribution()),
                        ],
                      ),
          ),
        ]),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.title, required this.sub, required this.onTap, this.icon, this.color, this.leading});
  final String title;
  final String sub;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            leading ??
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(color: color ?? LoclColors.lilac, borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: LoclColors.onColor(color ?? LoclColors.lilac), size: 20),
                ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: LoclType.textStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (sub.isNotEmpty) Text(sub, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
        ),
      );
}
