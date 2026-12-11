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

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Zur Liste', style: LoclType.heading),
        const SizedBox(height: 14),
        Flexible(
          child: ListView(shrinkWrap: true, children: [
            for (final l in store.myLists)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  color: LoclColors.cream,
                  padding: const EdgeInsets.all(10),
                  onTap: _busy || l.spotIds.contains(widget.spot.id) ? null : () => _add(() async => l),
                  child: Row(children: [
                    Container(width: 44, height: 44, decoration: BoxDecoration(color: l.color, borderRadius: BorderRadius.circular(14))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.title, style: LoclType.card.copyWith(fontSize: 16)),
                      Text('${l.spotIds.length} Spots', style: LoclType.meta),
                    ])),
                    Icon(l.spotIds.contains(widget.spot.id) ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                        color: l.spotIds.contains(widget.spot.id) ? LoclColors.mint : LoclColors.ink),
                  ]),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _name,
              textInputAction: TextInputAction.done,
              maxLength: 60,
              decoration: loclInput('Neue Liste', hint: 'z. B. Sonntagsbrunch'),
            ),
          ),
          const SizedBox(width: 10),
          LoclButton(
            label: 'Anlegen',
            onPressed: _busy
                ? null
                : () {
                    final title = _name.text.trim();
                    if (title.isEmpty) return;
                    _add(() => store.createList(title));
                  },
          ),
        ]),
      ]),
    );
  }
}
