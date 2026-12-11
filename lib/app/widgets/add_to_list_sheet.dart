import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import 'common.dart';

/// Bottom-Sheet: Spot zu einer eigenen Liste hinzufügen oder neue Liste anlegen.
Future<void> showAddToListSheet(BuildContext context, LoclSpot spot) {
  final store = context.store;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => StoreScope(
      store: store,
      child: _AddToListSheet(spot: spot, parent: context),
    ),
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

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done(String listTitle) {
    Navigator.of(context).pop();
    showLoclSnack(widget.parent, '${widget.spot.name} ist jetzt in „$listTitle“');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Zur Liste', style: LoclType.heading),
        const SizedBox(height: 14),
        for (final l in store.myLists)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SoftCard(
              color: LoclColors.cream,
              padding: const EdgeInsets.all(10),
              onTap: () {
                store.addToList(l.id, widget.spot.id);
                _done(l.title);
              },
              child: Row(children: [
                Container(width: 44, height: 44, decoration: BoxDecoration(color: l.color, borderRadius: BorderRadius.circular(14))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.title, style: LoclType.card.copyWith(fontSize: 16)),
                  Text(l.subtitle, style: LoclType.meta),
                ])),
                Icon(l.spotIds.contains(widget.spot.id) ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                    color: l.spotIds.contains(widget.spot.id) ? LoclColors.mint : LoclColors.ink),
              ]),
            ),
          ),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _name,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Neue Liste',
                hintText: 'z. B. Sonntagsbrunch',
                filled: true,
                fillColor: LoclColors.lilac,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              ),
            ),
          ),
          const SizedBox(width: 10),
          LoclButton(
            label: 'Anlegen',
            onPressed: () {
              final title = _name.text.trim();
              if (title.isEmpty) return;
              final l = store.createList(title);
              store.addToList(l.id, widget.spot.id);
              _done(title);
            },
          ),
        ]),
      ]),
    );
  }
}
