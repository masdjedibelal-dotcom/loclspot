import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../../services/auth_service.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/profile_grid.dart';
import 'shell_screen.dart';

/// Eigenes Profil: besuchte Orte, Empfehlungen, Treffen, Einstellungen.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _tab = 'Besucht';

  void _onAuth() => setState(() {});

  @override
  void initState() {
    super.initState();
    AuthService.instance.addListener(_onAuth);
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onAuth);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final auth = AuthService.instance;
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Gast';
    final handle = name == 'Gast' ? 'gast' : name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '.');
    final visited = store.visitedSpots.map(store.spot).whereType<LoclSpot>().toList();
    final saved = store.savedSpots.map(store.spot).whereType<LoclSpot>().toList();
    final meetups = store.upcomingMeetups.where((m) => store.isJoined(m.id)).toList();

    final tiles = switch (_tab) {
      'Gespeichert' => [for (final s in saved) ProfileTile(title: s.name, color: s.mood.color, onTap: () => LoclRoutes.spot(context, s.id))],
      'Treffen' => [for (final m in meetups) ProfileTile(title: '${m.title}\n${m.dayShort} ${m.timeText}', color: LoclColors.violet, onTap: () => LoclRoutes.meetup(context, m.id))],
      _ => [for (final s in visited) ProfileTile(title: s.name, color: s.mood.color, onTap: () => LoclRoutes.spot(context, s.id))],
    };

    return SafeArea(
      bottom: false,
      child: ListView(padding: EdgeInsets.fromLTRB(20, 8, 20, tabBarSpace(context)), children: [
        Row(children: [
          Expanded(child: Text('@$handle', style: LoclType.textStrong.copyWith(fontSize: 16))),
          RoundIconButton(icon: Icons.tune_rounded, label: 'Einstellungen', onPressed: () => _settings(context)),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          LoclAvatar(initials: name.characters.first.toUpperCase(), imageUrl: user?.photoUrl,
              background: LoclColors.butter, size: 84, storyRing: true),
          const SizedBox(width: 18),
          Expanded(
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              profileStat('${visited.length}', 'Orte'),
              profileStat('${store.myLists.length}', 'Listen'),
              profileStat('${store.friends.length}', 'Freunde'),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Text(name, style: LoclType.heading.copyWith(fontSize: 22)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final i in store.interests) InfoPill(i, color: LoclColors.butter),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: LoclButton(label: 'Meine Listen', expand: true, height: 46, variant: LoclButtonVariant.soft,
                onPressed: () => context.findAncestorStateOfType<ShellScreenState>()?.selectTab(2)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: LoclButton(label: 'Freunde einladen', expand: true, height: 46,
                onPressed: () => showLoclSnack(context, 'Einladungslink kopiert')),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          for (final t in ['Besucht', 'Gespeichert', 'Treffen'])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
            ),
        ]),
        const SizedBox(height: 12),
        tiles.isEmpty
            ? Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('Noch nichts hier.', style: LoclType.text.copyWith(color: LoclColors.grey))))
            : ProfileGrid(tiles: tiles),
      ]),
    );
  }

  void _settings(BuildContext context) {
    final auth = AuthService.instance;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Datenschutz', style: LoclType.textStrong),
              onTap: () => launchUrl(Uri.parse('https://locl.app/privacy'), mode: LaunchMode.externalApplication),
            ),
            if (auth.currentUser != null) ...[
              ListTile(
                leading: const Icon(Icons.logout_rounded),
                title: const Text('Abmelden', style: LoclType.textStrong),
                onTap: () async {
                  Navigator.of(c).pop();
                  await auth.signOut();
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: LoclColors.pink),
                title: Text('Konto löschen', style: LoclType.textStrong.copyWith(color: LoclColors.pink)),
                onTap: () async {
                  Navigator.of(c).pop();
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: const Text('Konto löschen?', style: LoclType.heading),
                      content: const Text('Dein Konto und deine Listen werden dauerhaft gelöscht.', style: LoclType.text),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Abbrechen')),
                        TextButton(onPressed: () => Navigator.of(d).pop(true), child: const Text('Löschen')),
                      ],
                    ),
                  );
                  if (ok == true) await auth.deleteAccount();
                },
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
