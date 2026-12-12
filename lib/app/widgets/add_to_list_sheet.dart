import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import 'auth_gate.dart';
import 'common.dart';

/// Bottom-Sheet: Spot zu einer eigenen Liste hinzufügen oder neue Liste anlegen.
Future<void> showAddToListSheet(BuildContext context, LoclSpot spot) async {
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um Listen anzulegen.')) return;
  if (!context.mounted) return;
  final store = context.store;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => StoreScope(store: store, child: _AddToListSheet(spot: spot, parent: context)),
  );
}

class _AddToListSheet extends StatefulWidget {
  const _AddToListSheet({required this.spot, required this.parent});
  final LoclSpot spot;
  final BuildContext parent;

  @override
  State<_AddToListSheet> createState() => _AddToListSheetState();
}

class _AddToListSheetState extends State<_AddToListSheet> {
  final _name = TextEditingController();
  bool _busy = false;
  bool _loading = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _refresh(); });
  }

  /// Listen frisch laden, damit das Blatt nie leer wirkt, obwohl es Listen gibt.
  Future<void> _refresh() async {
    final store = context.store;
    final uid = store.userId;
    try {
      if (uid != null) store.myLists = await store.api.listsOf(uid);
    } catch (_) {}
    if (mounted) setState(() {
      _loading = false;
      _creating = store.myLists.isEmpty;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add(Future<LoclList> Function() getList) async {
    setState(() => _busy = true);
    final store = context.store;
    try {
      final l = await getList();
      await store.addToList(l, widget.spot.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      showLoclSnack(widget.parent, '${widget.spot.name} ist jetzt in „${l.title}“');
    } catch (e) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es nochmal.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _create() {
    final title = _name.text.trim();
    if (title.isEmpty || _busy) return;
    _add(() => context.store.createList(title));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final lists = store.myLists;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Zur Liste', style: LoclType.heading),
        Text(widget.spot.name, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: LoclColors.pink)))
        else ...[
          if (lists.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                const Icon(Icons.bookmark_add_outlined, color: LoclColors.pink),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Du hast noch keine Liste. Leg deine erste an, z. B. „Sonntagsbrunch“ oder „Mit Freunden testen“.',
                      style: LoclType.text.copyWith(fontSize: 14)),
                ),
              ]),
            )
          else
            Flexible(
              child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                for (final l in lists)
                  _ListRow(
                    list: l,
                    inside: l.spotIds.contains(widget.spot.id),
                    onTap: _busy || l.spotIds.contains(widget.spot.id) ? null : () => _add(() async => l),
                  ),
              ]),
            ),
          const SizedBox(height: 6),
          if (!_creating)
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() => _creating = true),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: LoclColors.line, width: 1.5),
                    ),
                    child: const Icon(Icons.add_rounded, color: LoclColors.pink),
                  ),
                  const SizedBox(width: 12),
                  Text('Neue Liste', style: LoclType.textStrong.copyWith(fontSize: 15)),
                ]),
              ),
            )
          else ...[
            TextField(
              controller: _name,
              autofocus: lists.isNotEmpty,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 60,
              onSubmitted: (_) => _create(),
              decoration: loclInput('Name der neuen Liste', hint: 'z. B. Sonntagsbrunch'),
            ),
            const SizedBox(height: 4),
            LoclButton(label: 'Anlegen und speichern', expand: true, onPressed: _busy ? null : _create),
          ],
        ],
      ]),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({required this.list, required this.inside, this.onTap});
  final LoclList list;
  final bool inside;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 44, height: 44,
                child: list.coverUrl != null
                    ? NetImage(list.coverUrl!, fit: BoxFit.cover, errorBuilder: (c, e, st) => ColoredBox(color: list.color))
                    : ColoredBox(color: list.color),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(list.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
                Text(list.spotIds.length == 1 ? '1 Spot' : plural(list.spotIds.length, 'Spot', 'Spots'), style: LoclType.meta.copyWith(fontSize: 12)),
              ]),
            ),
            if (inside)
              Text('Gespeichert', style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w700))
            else
              Icon(Icons.add_circle_outline_rounded, color: LoclColors.ink),
          ]),
        ),
      );
}
