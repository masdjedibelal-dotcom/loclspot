import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/apple_sign_in.dart';
import '../data/models.dart';
import '../data/locl_store.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';

/// Eigenes Profil: Gast-Login, Zahlen, besuchte Spots, Einstellungen.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _tab = 'Besucht';
  List<LoclSpot> _spots = [];
  Set<String> _loadedFor = {};
  bool _busy = false;

  Future<void> _ensureSpots(Set<String> ids) async {
    if (ids.length == _loadedFor.length && ids.containsAll(_loadedFor)) return;
    _loadedFor = ids;
    final store = context.store;
    final spots = await store.fetchSpots(ids.toList());
    await store.ensureInfo(spots);
    if (mounted) setState(() => _spots = spots);
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      await signInWithApple(context.store);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Anmeldung hat nicht geklappt.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final me = context.store.me;
    final r = await showTextPrompt(context,
        title: 'Profil bearbeiten', label: 'Name', initial: me?.name ?? '',
        secondLabel: 'Nutzername (ohne @)', secondInitial: me?.username ?? '');
    if (r == null || !mounted) return;
    final username = r.$2.replaceAll('@', '').trim().toLowerCase();
    if (username.isNotEmpty && !RegExp(r'^[a-z0-9._]{3,24}$').hasMatch(username)) {
      showLoclSnack(context, 'Nutzername: 3 bis 24 Zeichen, nur a–z, 0–9, Punkt und Unterstrich.');
      return;
    }
    try {
      await context.store.updateProfile(displayName: r.$1, username: username.isEmpty ? null : username);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Der Nutzername ist schon vergeben.');
    }
  }

  Future<void> _editBio() async {
    final r = await showTextPrompt(context,
        title: 'Über dich', label: 'Kurzbeschreibung', hint: 'z. B. Kaffee-Fan aus dem Glockenbach',
        initial: context.store.me?.bio ?? '');
    if (r == null || !mounted) return;
    try {
      await context.store.updateProfile(bio: r.$1.length > 150 ? r.$1.substring(0, 150) : r.$1);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Speichern hat nicht geklappt.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    if (!store.signedIn) return _guest(context);
    final me = store.me;
    final ids = _tab == 'Gespeichert' ? store.saved : store.visited;
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureSpots(ids));
    final shown = _spots.where((s) => ids.contains(s.id)).toList();
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, tabBarSpace(context)), children: [
          Row(children: [
            Expanded(child: Text(me?.handle.isNotEmpty == true ? me!.handle : 'Dein Profil', style: LoclType.textStrong.copyWith(fontSize: 16))),
            RoundIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Freunde finden', onPressed: () => LoclRoutes.friends(context)),
            const SizedBox(width: 8),
            RoundIconButton(icon: Icons.tune_rounded, label: 'Einstellungen', onPressed: () => _settings(context)),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            if (me != null) personAvatarOf(me, size: 84),
            const SizedBox(width: 18),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                _stat('${store.visited.length}', 'Spots'),
                _stat('${store.myLists.length}', 'Listen'),
                _stat('${store.following.length}', 'Folge ich'),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Text(me?.displayName ?? '', style: LoclType.heading.copyWith(fontSize: 22)),
          if (me?.bio != null) ...[
            const SizedBox(height: 4),
            Text(me!.bio!, style: LoclType.text.copyWith(fontSize: 15)),
          ] else
            TextButton(onPressed: _editBio, style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                child: Text('+ Kurzbeschreibung hinzufügen', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
          if (me?.username == null)
            TextButton(onPressed: _edit, style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text('Nutzernamen wählen, damit Freunde dich finden', style: LoclType.textStrong.copyWith(color: LoclColors.pink))),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final i in store.interests) InfoPill(i, color: LoclColors.butter)]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: LoclButton(label: 'Profil bearbeiten', expand: true, height: 46, variant: LoclButtonVariant.soft, onPressed: _edit)),
            const SizedBox(width: 10),
            Expanded(child: LoclButton(label: 'Profil teilen', expand: true, height: 46, variant: LoclButtonVariant.soft,
                onPressed: () => SharePlus.instance.share(ShareParams(
                    text: me?.username != null ? 'Folg mir auf locl: @${me!.username}' : 'Komm zu locl und zeig mir deine Lieblingsorte!')))),
          ]),
          const SizedBox(height: 16),
          _NeighbourhoodProgress(store: store),
          const SizedBox(height: 16),
          Row(children: [
            for (final t in ['Besucht', 'Gespeichert'])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
              ),
          ]),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(_tab == 'Besucht' ? 'Markier Spots mit „Ich war hier“ oder poste einen Moment vor Ort.' : 'Noch nichts gespeichert.',
                    textAlign: TextAlign.center, style: LoclType.text.copyWith(color: LoclColors.grey)),
              ),
            ),
          GridView.count(
            crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6, crossAxisSpacing: 6,
            children: [
              for (final s in shown)
                GestureDetector(
                  onTap: () => LoclRoutes.spot(context, s),
                  child: Container(
                    decoration: BoxDecoration(color: s.mood.color, borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.all(8),
                    alignment: Alignment.bottomLeft,
                    child: Text(s.name, maxLines: 3, overflow: TextOverflow.ellipsis,
                        style: LoclType.meta.copyWith(color: s.mood.onColor, fontWeight: FontWeight.w800)),
                  ),
                ),
            ],
          ),
        ]),
      ),
    );
  }

  Widget _stat(String v, String l) => Column(children: [Text(v, style: LoclType.heading), Text(l, style: LoclType.meta)]);

  Widget _guest(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        body: SafeArea(
          bottom: false,
          child: ListView(padding: EdgeInsets.fromLTRB(20, 30, 20, tabBarSpace(context)), children: [
            Text('Mach mit', style: LoclType.title),
            const SizedBox(height: 10),
            Text('Mit Konto kannst du Momente vor Ort posten, Listen anlegen, Gruppen beitreten und Freunden folgen.',
                style: LoclType.text),
            const SizedBox(height: 20),
            LoclButton(label: 'Mit Apple anmelden', icon: Icons.apple, variant: LoclButtonVariant.dark, expand: true,
                onPressed: _busy ? null : _signIn),
            const SizedBox(height: 20),
            TextButton(
              onPressed: () => launchUrl(Uri.parse('https://locl.app/privacy'), mode: LaunchMode.externalApplication),
              child: const Text('Datenschutz'),
            ),
          ]),
        ),
      );

  void _settings(BuildContext context) {
    final store = context.store;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(
              secondary: const Icon(Icons.dark_mode_outlined),
              title: Text('Dunkelmodus', style: LoclType.textStrong),
              value: LoclTheme.dark.value,
              onChanged: (v) async {
                Navigator.of(c).pop();
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool(LoclTheme.prefKey, v);
                LoclTheme.dark.value = v;
              },
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: Text('Datenschutz', style: LoclType.textStrong),
              onTap: () => launchUrl(Uri.parse('https://locl.app/privacy'), mode: LaunchMode.externalApplication),
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: Text('Abmelden', style: LoclType.textStrong),
              onTap: () async {
                Navigator.of(c).pop();
                await store.signOut();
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
                    title: Text('Konto löschen?', style: LoclType.heading),
                    content: Text('Dein Konto, deine Momente, Listen und Gruppen werden dauerhaft gelöscht.', style: LoclType.text),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Abbrechen')),
                      TextButton(onPressed: () => Navigator.of(d).pop(true), child: const Text('Löschen')),
                    ],
                  ),
                );
                if (ok == true) {
                  try {
                    await store.deleteAccount();
                  } catch (_) {
                    if (context.mounted) showLoclSnack(context, 'Löschen hat nicht geklappt. Versuch es nochmal.');
                  }
                }
              },
            ),
          ]),
        ),
      ),
    );
  }
}


/// Viertel-Fortschritt: wie viele Spots im Umkreis von 1 km schon entdeckt sind,
/// aufgeteilt nach Kategorie.
class _NeighbourhoodProgress extends StatelessWidget {
  const _NeighbourhoodProgress({required this.store});
  final LoclStore store;

  @override
  Widget build(BuildContext context) {
    final around = store.nearby.where((s) => (s.distanceKm ?? 99) <= 1.0).toList();
    if (around.length < 3) return const SizedBox.shrink();
    final done = around.where((s) => store.hasVisited(s.id)).length;
    final byCat = <String, (int, int)>{};
    for (final s in around) {
      final c = s.categoryLabel;
      final (d, t) = byCat[c] ?? (0, 0);
      byCat[c] = (d + (store.hasVisited(s.id) ? 1 : 0), t + 1);
    }
    final cats = byCat.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    final pct = done / around.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Dein Viertel', style: LoclType.heading)),
            Text('$done von ${around.length} entdeckt', style: LoclType.meta),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: pct, minHeight: 10,
              backgroundColor: LoclColors.line, color: LoclColors.pink,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in cats.take(4))
              InfoPill('${c.key} ${c.value.$1}/${c.value.$2}', color: c.value.$1 == c.value.$2 ? LoclColors.mint : null),
          ]),
          const SizedBox(height: 6),
          Text(done == 0
              ? 'Alles im Umkreis von 1 km. Markier Spots mit „Ich bin hier“.'
              : pct >= 1 ? 'Du kennst dein Viertel komplett.' : 'Noch ${around.length - done} Spots in deiner Nähe warten auf dich.',
              style: LoclType.meta.copyWith(color: LoclColors.grey)),
        ]),
      ),
    );
  }
}
