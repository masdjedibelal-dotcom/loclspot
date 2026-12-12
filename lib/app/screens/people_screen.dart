import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';
import 'groups_screen.dart';

/// Community: Chats (DMs) und Gruppen an einem Ort. Freunde findet man oben rechts.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  int _tab = 0;
  static const _tabs = ['Chats', 'Gruppen'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TabHeader(title: 'Community', actions: [
            RoundIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Freunde finden', onPressed: () => LoclRoutes.friends(context)),
            if (_tab == 1)
              RoundIconButton(
                icon: Icons.add_rounded, label: 'Gruppe gründen', background: LoclColors.pink, foreground: LoclColors.white,
                onPressed: () => GroupsScreen.create(context),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(children: [
              for (var i = 0; i < _tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LoclChip(label: _tabs[i], selected: _tab == i, onTap: () => setState(() => _tab = i)),
                ),
            ]),
          ),
          Expanded(
            child: IndexedStack(index: _tab, children: const [
              InboxScreen(embedded: true),
              GroupsScreen(embedded: true),
            ]),
          ),
        ]),
      ),
    );
  }
}
