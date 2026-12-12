import 'package:flutter/material.dart';
import '../data/here.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/text_prompt.dart';
import '../../config/app_config.dart';
import '../widgets/legal_links.dart';

/// Profilbild aus der Mediathek wählen und hochladen.
Future<void> changeAvatar(BuildContext context) async {
  try {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (file == null || !context.mounted) return;
    final bytes = await file.readAsBytes();
    final name = file.name.toLowerCase();
    if (!context.mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      showLoclSnack(context, 'Das Bild ist zu groß (max. 5 MB).');
      return;
    }
    await context.store.uploadAvatar(bytes, name.contains('.') ? name.split('.').last : 'jpg');
    if (context.mounted) showLoclSnack(context, 'Profilbild gespeichert.');
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Das Profilbild konnte nicht gespeichert werden.');
  }
}

Future<void> editNameAndUsername(BuildContext context) async {
  final me = context.store.me;
  final r = await showTextPrompt(context,
      title: 'Name und Nutzername', label: 'Name', initial: me?.name ?? '',
      secondLabel: 'Nutzername (ohne @)', secondInitial: me?.username ?? '');
  if (r == null || !context.mounted) return;
  final username = r.$2.replaceAll('@', '').trim().toLowerCase();
  if (username.isNotEmpty && !RegExp(r'^[a-z0-9._]{3,24}$').hasMatch(username)) {
    showLoclSnack(context, 'Nutzername: 3 bis 24 Zeichen, nur a–z, 0–9, Punkt und Unterstrich.');
    return;
  }
  try {
    await context.store.updateProfile(displayName: r.$1, username: username.isEmpty ? null : username);
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Der Nutzername ist schon vergeben.');
  }
}

Future<void> editBio(BuildContext context) async {
  final r = await showTextPrompt(context,
      title: 'Über dich', label: 'Kurzbeschreibung', hint: 'z. B. Kaffee-Fan aus dem Glockenbach',
      initial: context.store.me?.bio ?? '', maxLength: 150);
  if (r == null || !context.mounted) return;
  try {
    await context.store.updateProfile(bio: r.$1);
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Speichern hat nicht geklappt.');
  }
}

/// Einstellungen wie in Social Apps: Profil, Darstellung, Privatsphäre,
/// Hilfe, Konto. Privatsphäre wird in Klartext erklärt.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final me = store.me;
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Einstellungen'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        _Section('Profil', [
          ListTile(
            leading: me != null ? personAvatarOf(me, size: 40) : const Icon(Icons.account_circle_outlined),
            title: Text('Profilbild ändern', style: LoclType.textStrong),
            subtitle: Text('Aus deinen Fotos wählen', style: LoclType.meta),
            onTap: () => changeAvatar(context),
          ),
          _Tile(Icons.badge_outlined, 'Name und Nutzername',
              me?.username != null ? '${me!.name} · @${me.username}' : (me?.name ?? ''), () => editNameAndUsername(context)),
          _Tile(Icons.short_text_rounded, 'Über dich', me?.bio ?? 'Noch leer', () => editBio(context)),
        ]),
        _Section('Mitteilungen', [const _HereTile()]),
        _Section('Privatsphäre', [
          SwitchListTile(
            secondary: const Icon(Icons.share_location_outlined),
            title: Text('Standort mit Freunden teilen', style: LoclType.textStrong),
            subtitle: Text('Freunde sehen ungefähr, in welcher Gegend du bist (auf ca. 1 km gerundet, verschwindet nach 3 Std.). Nur Freunde, die dir auch folgen.',
                style: LoclType.meta),
            value: store.sharingLocation,
            activeTrackColor: LoclColors.pink,
            onChanged: (v) => store.setSharingLocation(v).catchError((_) {
              if (context.mounted) showLoclSnack(context, 'Das klappt gerade nicht.');
            }),
          ),
        ]),
        _Section('Darstellung', [
          ValueListenableBuilder<bool>(
            valueListenable: LoclTheme.dark,
            builder: (_, dark, __) => SwitchListTile(
              secondary: Icon(dark ? Icons.dark_mode_rounded : Icons.light_mode_outlined),
              title: Text('Dunkelmodus', style: LoclType.textStrong),
              subtitle: Text(dark ? 'An' : 'Aus', style: LoclType.meta),
              value: dark,
              activeTrackColor: LoclColors.pink,
              onChanged: (v) async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool(LoclTheme.prefKey, v);
                LoclTheme.dark.value = v;
              },
            ),
          ),
        ]),
        _Section('Privatsphäre', [
          const _Explain(Icons.public_rounded, 'Dein Profil',
              'Name, Nutzername, Profilbild und Kurzbeschreibung sieht jeder bei dale. Deine Listen sind öffentlich, wenn du sie teilst.'),
          const _Explain(Icons.photo_camera_outlined, 'Deine Momente',
              'Foto oder Video sehen alle angemeldeten Leute, Gäste nur Ort und Text. Momente verschwinden nach 24 Stunden von selbst, du kannst sie vorher löschen.'),
          const _Explain(Icons.location_on_outlined, 'Dein Standort',
              'Wir nutzen ihn nur, um Spots in deiner Nähe zu finden und zu prüfen, ob du beim Posten wirklich vor Ort bist. Deine genaue Position speichern wir nicht sichtbar, niemand sieht, wo du gerade bist.'),
          const _Explain(Icons.groups_2_outlined, 'Wer wo ist',
              'Andere sehen an einem Spot nur, wie viele Leute gerade da sind oder gleich kommen. Namen, Check-ins und „Ich komm vorbei“ sehen nur Freunde, also Leute, mit denen ihr euch gegenseitig folgt.'),
          const _Explain(Icons.chat_bubble_outline_rounded, 'Nachrichten',
              'Direktnachrichten sehen nur du und die andere Person. Wer dir nicht folgt, kann dir nur eine Anfrage schicken, bis du antwortest. Gruppen-Chats sehen nur Mitglieder der Gruppe.'),
          _Tile(Icons.block_rounded, 'Blockierte Personen', 'Sie können dir nicht schreiben', () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _BlockedScreen()));
          }),
          _Tile(Icons.settings_outlined, 'Standort und Kamera', 'In den iPhone-Einstellungen ändern',
              () => launchUrl(Uri.parse('app-settings:'))),
        ]),
        _Section('Hilfe', [
          _Tile(Icons.flag_outlined, 'Problem melden', 'Schreib uns, was nicht klappt',
              () => launchUrl(Uri.parse('mailto:${AppConfig.supportEmail}?subject=Problem%20in%20dale'))),
        ]),
        _Section('Rechtliches', [
          _Tile(Icons.privacy_tip_outlined, LegalPage.privacy.title, null, LegalPage.privacy.open),
          _Tile(Icons.description_outlined, LegalPage.terms.title, null, LegalPage.terms.open),
          _Tile(Icons.handshake_outlined, LegalPage.community.title, 'Was bei dale okay ist und was nicht', LegalPage.community.open),
          _Tile(Icons.info_outline_rounded, LegalPage.imprint.title, null, LegalPage.imprint.open),
        ]),
        _Section('Konto', [
          _Tile(Icons.logout_rounded, 'Abmelden', null, () async {
            Navigator.of(context).pop();
            await store.signOut();
          }),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: LoclColors.pink),
            title: Text('Konto löschen', style: LoclType.textStrong.copyWith(color: LoclColors.pink)),
            subtitle: Text('Löscht alles dauerhaft', style: LoclType.meta),
            onTap: () => _delete(context),
          ),
        ]),
      ]),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final store = context.store;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Konto löschen?', style: LoclType.heading),
        content: Text('Dein Konto, deine Momente, Listen, Nachrichten und Gruppen werden dauerhaft gelöscht.', style: LoclType.text),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.of(d).pop(true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      Navigator.of(context).pop();
      await store.deleteAccount();
    } catch (_) {
      if (context.mounted) showLoclSnack(context, 'Löschen hat nicht geklappt. Versuch es nochmal.');
    }
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
            child: Text(title.toUpperCase(), style: LoclType.meta.copyWith(letterSpacing: 1.1, fontWeight: FontWeight.w700)),
          ),
          Container(
            decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(20)),
            child: Column(children: children),
          ),
        ]),
      );
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.title, this.sub, this.onTap);
  final IconData icon;
  final String title;
  final String? sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: LoclColors.ink),
        title: Text(title, style: LoclType.textStrong),
        subtitle: sub == null || sub!.isEmpty ? null : Text(sub!, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );
}

class _Explain extends StatelessWidget {
  const _Explain(this.icon, this.title, this.text);
  final IconData icon;
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: LoclColors.ink),
        title: Text(title, style: LoclType.textStrong),
        subtitle: Text(text, style: LoclType.meta.copyWith(height: 1.35)),
      );
}

class _BlockedScreen extends StatefulWidget {
  const _BlockedScreen();
  @override
  State<_BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<_BlockedScreen> {
  List<LoclPerson>? _people;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await context.store.api.blockedPeople();
      if (mounted) setState(() => _people = p);
    } catch (_) {
      if (mounted) setState(() => _people = []);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.white,
        appBar: loclAppBar('Blockiert'),
        body: _people == null
            ? const Center(child: CircularProgressIndicator(color: LoclColors.pink))
            : _people!.isEmpty
                ? Center(child: Text('Du hast niemanden blockiert.', style: LoclType.meta))
                : ListView(children: [
                    for (final p in _people!)
                      ListTile(
                        leading: personAvatarOf(p, size: 40),
                        title: Text(p.name, style: LoclType.textStrong),
                        trailing: TextButton(
                          onPressed: () async {
                            await context.store.api.unblock(p.id);
                            _load();
                          },
                          child: const Text('Freigeben'),
                        ),
                      ),
                  ]),
      );
}

/// "Bist du gerade hier?"-Hinweise per Geofencing an/aus.
class _HereTile extends StatefulWidget {
  const _HereTile();
  @override
  State<_HereTile> createState() => _HereTileState();
}

class _HereTileState extends State<_HereTile> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final on = await HereService.enabled();
    if (mounted) setState(() => _on = on);
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
        secondary: const Icon(Icons.where_to_vote_outlined),
        title: Text('„Bist du gerade hier?“', style: LoclType.textStrong),
        subtitle: Text('Hinweis, wenn du an gespeicherten Spots oder bei Freunden ankommst', style: LoclType.meta),
        value: _on ?? false,
        activeTrackColor: LoclColors.pink,
        onChanged: _on == null
            ? null
            : (v) async {
                final store = context.store;
                if (v && await HereService.status() != 'always') {
                  if (context.mounted) await HereService.explain(context, store);
                } else {
                  await HereService.setOff(!v, store);
                }
                await _read();
              },
      );
}
