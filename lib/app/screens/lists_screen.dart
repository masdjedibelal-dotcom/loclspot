import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

/// Alle Listen als Raster: eigene, gespeicherte und Creator-Listen.
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  String _filter = 'Alle';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final lists = switch (_filter) {
      'Meine' => store.myLists,
      'Creators' => store.creatorLists,
      'Gefolgt' => store.creatorLists.where((l) => store.isFollowing(l.owner.id)).toList(),
      _ => store.allLists,
    };
    return SafeArea(
      bottom: false,
      child: CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          sliver: SliverList.list(children: [
            Row(children: [
              const Expanded(child: Text('Listen', style: LoclType.title)),
              RoundIconButton(icon: Icons.add_rounded, label: 'Neue Liste',
                  background: LoclColors.pink, foreground: LoclColors.white,
                  onPressed: () => _newList(context)),
            ]),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in ['Alle', 'Meine', 'Gefolgt', 'Creators'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LoclChip(label: f, selected: _filter == f, onTap: () => setState(() => _filter = f)),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
          ]),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, tabBarSpace(context)),
          sliver: SliverGrid.count(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.98,
            children: [
              _NewListTile(onTap: () => _newList(context)),
              for (final l in lists) _cover(context, l),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _cover(BuildContext context, LoclList l) => LoclListCover(
        title: l.title,
        subtitle: l.subtitle,
        color: l.color,
        owner: personAvatar(l.owner),
        onTap: () => LoclRoutes.list(context, l.id),
      );

  Future<void> _newList(BuildContext context) async {
    final store = context.store;
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Neue Liste', style: LoclType.heading),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'z. B. Sonntagsbrunch'),
          onSubmitted: (v) => Navigator.of(c).pop(v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.of(c).pop(controller.text), child: const Text('Anlegen')),
        ],
      ),
    );
    controller.dispose();
    if (title == null || title.trim().isEmpty || !context.mounted) return;
    final l = store.createList(title.trim());
    LoclRoutes.list(context, l.id);
  }
}

class _NewListTile extends StatelessWidget {
  const _NewListTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Neue Liste',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(LoclRadius.m),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(LoclRadius.m),
              border: Border.all(color: const Color(0xFFD9D0E5), width: 2.5),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 48, height: 48,
                decoration: const BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle),
                child: const Icon(Icons.add_rounded, color: LoclColors.white),
              ),
              const SizedBox(height: 8),
              const Text('Neue Liste', style: LoclType.textStrong),
            ]),
          ),
        ),
      );
}
