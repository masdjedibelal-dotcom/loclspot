import '../data/analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/here.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/event_kinds.dart';
import '../widgets/username_field.dart';
import 'onboarding_screen.dart' show loclInterests;
import '../widgets/legal_links.dart';
import '../widgets/taste_parts.dart';

/// Profilbild: Kamera oder Mediathek, dann hochladen.
Future<void> changeAvatar(BuildContext context) async {
  final source = await showGlassSheet<ImageSource>(
    context,
    builder: (c) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const DaleIcon(DaleIcons.camera),
              title: Text('Foto aufnehmen', style: LoclType.textStrong),
              onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text('Aus Mediathek wählen', style: LoclType.textStrong),
              onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    ),
  );
  if (source == null || !context.mounted) return;
  try {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 800, imageQuality: 85, preferredCameraDevice: CameraDevice.front);
    if (file == null || !context.mounted) return;
    final bytes = await file.readAsBytes();
    final name = file.name.toLowerCase();
    if (!context.mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      showLoclSnack(context, 'Das Foto ist zu groß (höchstens 5 MB).');
      return;
    }
    await context.store.uploadAvatar(bytes, name.contains('.') ? name.split('.').last : 'jpg');
    HapticFeedback.mediumImpact();
    if (context.mounted) showLoclSnack(context, 'Profilbild gespeichert.');
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Speichern hat nicht geklappt. Versuch es gleich nochmal.');
  }
}


/// Ein Blatt für alles: Foto, Name, Nutzername (live geprüft), Bio, Interessen.
Future<void> editProfile(BuildContext context) async {
  final store = context.store;
  final me = store.me;
  if (me == null) return;
  final name = TextEditingController(text: me.name);
  final user = TextEditingController(text: me.username ?? '');
  final bio = TextEditingController(text: me.bio ?? '');
  final interests = {...store.interests};
  var userOk = me.username != null;
  // Belal 14.12.: Blatt reichte bis unter die Statusleiste, Speichern war
  // nach dem Hochladen nicht zu sehen. Jetzt: fester Kopf mit Schließen und
  // Speichern, Inhalt scrollt darunter. Keine Figur mehr (Karte zeigt Foto).
  final save = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final canSave = userOk && name.text.trim().isNotEmpty;
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.92),
          decoration: BoxDecoration(color: LoclColors.white, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 12, 6),
              child: Row(children: [
                IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Schließen', onPressed: () => Navigator.pop(c, false)),
                Expanded(child: Text('Profil bearbeiten', textAlign: TextAlign.center, style: LoclType.heading.copyWith(fontSize: 17))),
                TextButton(
                  onPressed: canSave ? () => Navigator.pop(c, true) : null,
                  child: Text('Speichern', style: LoclType.textStrong.copyWith(color: canSave ? LoclColors.pink : LoclColors.grey)),
                ),
              ]),
            ),
            Divider(height: 1, color: LoclColors.line),
            Flexible(
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 16, 20, 28), children: [
                Center(
                  child: GestureDetector(
                    onTap: () async {
                      await changeAvatar(c);
                      set(() {});
                    },
                    child: Column(children: [
                      ListenableBuilder(listenable: store, builder: (_, __) => personAvatarOf(store.me ?? me, size: 76)),
                      const SizedBox(height: 6),
                      Text('Foto ändern', style: LoclType.textStrong.copyWith(fontSize: 14)),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(controller: name, maxLength: 50, textCapitalization: TextCapitalization.words, decoration: loclInput('Name'), onChanged: (_) => set(() {})),
                const SizedBox(height: 4),
                UsernameField(controller: user, check: store.api.usernameCheck, name: name.text, current: me.username, onStatus: (ok) => set(() => userOk = ok)),
                const SizedBox(height: 8),
                TextField(
                  controller: bio,
                  maxLength: 150,
                  minLines: 4,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: loclInput('Über dich', hint: 'z. B. Kaffee-Fan, neu in der Stadt'),
                ),
                const SizedBox(height: 6),
                Text('Interessen', style: LoclType.meta),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final (n, _) in loclInterests)
                    LoclChip(
                        label: n,
                        height: 32,
                        selected: interests.contains(n),
                        onTap: () => set(() => interests.contains(n) ? interests.remove(n) : interests.add(n))),
                ]),
                const SizedBox(height: 18),
                LoclButton(label: 'Speichern', expand: true, onPressed: canSave ? () => Navigator.pop(c, true) : null),
              ]),
            ),
          ]),
        );
      },
    ),
  );
  if (save == true && context.mounted) {
    final u = user.text.trim().toLowerCase().replaceAll('@', '');
    try {
      await store.updateProfile(
        displayName: name.text.trim(),
        username: u == me.username || u.isEmpty ? null : u,
        bio: bio.text.trim(),
      );
      store.setInterests(interests);
    } catch (e) {
      if (context.mounted) showLoclSnack(context, '$e'.contains('username') || '$e'.contains('23505') ? usernameErrorText(e) : 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }
  name.dispose();
  user.dispose();
  bio.dispose();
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
            title: Text('Profil bearbeiten', style: LoclType.textStrong),
            subtitle: Text(me?.username != null ? '${me!.name} · @${me.username}' : (me?.name ?? ''), style: LoclType.meta),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => editProfile(context),
          ),
        ]),
        // Belal 13.12.: wie Darstellung/Hilfe nur ein Eintrag, Tipp öffnet die Auswahl.
        _Section('Mitteilungen', [
          _Tile(Icons.notifications_none_rounded, 'Mitteilungen', null,
              () => _SubPage.open(context, 'Mitteilungen', (_) => [const _HereTile(), const _PrefTiles(push: true)])),
        ]),
        // Personalisierung (Belal 16.12.): Schalter, was dale weiß, zurücksetzen.
        _Section('Für dich', [
          _Tile(Icons.auto_awesome_outlined, 'Für dich anpassen', store.personalize ? 'An' : 'Aus', () => TasteScreen.open(context)),
        ]),
        // Belal 16.12.: ungeliebte Event-Arten (z. B. Weihnachtsmärkte) ausblenden.
        _Section('Events', [
          _Tile(
              Icons.event_note_outlined,
              'Event-Arten',
              null,
              () => _SubPage.open(context, 'Event-Arten', (context) {
                    final store = context.store;
                    return [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Text('Was du ausschaltest, zeigen wir dir in Home, Entdecken und bei Events nicht mehr.', style: LoclType.meta),
                      ),
                      for (final k in EventKind.all)
                        if (k != EventKind.sonst)
                          SwitchListTile(
                            secondary: EventKindBadge(k, size: 28),
                            title: Text(k.label, style: LoclType.textStrong),
                            value: !store.hiddenEventKinds.contains(k.id),
                            activeTrackColor: LoclColors.ink,
                            onChanged: (v) => store.setEventKindHidden(k.id, !v),
                          ),
                    ];
                  })),
        ]),
        _Section('Privatsphäre', [
          _Tile(
              Icons.lock_outline_rounded,
              'Privatsphäre',
              null,
              () => _SubPage.open(context, 'Privatsphäre', (context) {
                    final store = context.store;
                    return [
                      SwitchListTile(
                        secondary: const Icon(Icons.share_location_outlined),
                        title: Text('Standort mit deinen Connections teilen', style: LoclType.textStrong),
                        subtitle: Text('Nur Freunde sehen deine ungefähre Gegend (ca. 1 km), 3 Stunden lang.', style: LoclType.meta),
                        value: store.sharingLocation,
                        activeTrackColor: LoclColors.ink,
                        onChanged: (v) => store.setSharingLocation(v).catchError((_) {
                          if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
                        }),
                      ),
                      const _PrefTiles(push: false),
                      // Nutzungsstatistik und Fehlerberichte (PostHog EU), jederzeit abschaltbar.
                      ValueListenableBuilder<bool>(
                        valueListenable: Analytics.enabled,
                        builder: (_, on, __) => SwitchListTile(
                          secondary: const Icon(Icons.insights_outlined),
                          title: Text('Nutzungsstatistik teilen', style: LoclType.textStrong),
                          subtitle: Text('Hilft uns zu sehen, welche Funktionen genutzt werden und wo die App hakt. Ohne Inhalte, ohne Werbung, ohne Tracking über andere Apps.', style: LoclType.meta),
                          value: on,
                          activeTrackColor: LoclColors.ink,
                          onChanged: Analytics.setEnabled,
                        ),
                      ),
                      _Tile(Icons.block_rounded, 'Blockierte Personen', null, () {
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _BlockedScreen()));
                      }),
                      _Tile(Icons.settings_outlined, 'iPhone-Einstellungen', null,
                          () => launchUrl(Uri.parse('app-settings:'))),
                    ];
                  })),
        ]),
        _Section('Darstellung', [
          ValueListenableBuilder<bool>(
            valueListenable: LoclTheme.dark,
            builder: (_, dark, __) => SwitchListTile(
              secondary: Icon(dark ? Icons.dark_mode_rounded : Icons.light_mode_outlined),
              title: Text('Dunkelmodus', style: LoclType.textStrong),
              value: dark,
              activeTrackColor: LoclColors.ink,
              onChanged: (v) async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool(LoclTheme.prefKey, v);
                LoclTheme.dark.value = v;
              },
            ),
          ),
        ]),
        _Section('Hilfe', [
          _Tile(Icons.flag_outlined, 'Problem melden', null,
              () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeedbackScreen()))),
        ]),
        _Section('Rechtliches', [
          _Tile(Icons.shield_outlined, 'So schützt dale dich', null,
              () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _PrivacyExplained()))),
          _Tile(Icons.privacy_tip_outlined, LegalPage.privacy.title, null, LegalPage.privacy.open),
          _Tile(Icons.description_outlined, LegalPage.terms.title, null, LegalPage.terms.open),
          _Tile(Icons.handshake_outlined, LegalPage.community.title, null, LegalPage.community.open),
          _Tile(Icons.info_outline_rounded, LegalPage.imprint.title, null, LegalPage.imprint.open),
          // Belal 15.12. abends: die Quellenzeile steht nicht mehr im Home,
          // sondern hier sichtbar ohne Antippen (OSM: ODbL-Nennung).
          _Tile(Icons.photo_outlined, LegalPage.credits.title, 'Ortsdaten © OpenStreetMap-Mitwirkende (ODbL) · Fotos von Google und Wikimedia Commons',
              LegalPage.credits.open),
        ]),
        _Section('Konto', [
          _Tile(Icons.logout_rounded, 'Abmelden', null, () async {
            Navigator.of(context).pop();
            await store.signOut();
          }),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE5484D)),
            title: Text('Konto löschen', style: LoclType.textStrong.copyWith(color: const Color(0xFFE5484D))),
            onTap: () => _delete(context),
          ),
        ]),
      ]),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final store = context.store;
    final ok = await showGlassConfirm(context,
        title: 'Konto löschen?', text: 'Dein Konto, deine Momente, Listen, Nachrichten und Gruppen werden dauerhaft gelöscht.', action: 'Löschen');
    if (ok != true || !context.mounted) return;
    try {
      Navigator.of(context).pop();
      await store.deleteAccount();
    } catch (_) {
      if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }
}

/// Unterseite der Einstellungen (Mitteilungen, Privatsphäre).
class _SubPage extends StatelessWidget {
  const _SubPage(this.title, this.build_);
  final String title;
  final List<Widget> Function(BuildContext) build_;

  static Future<void> open(BuildContext context, String title, List<Widget> Function(BuildContext) b) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => _SubPage(title, b)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: context.store,
        builder: (context, _) => Scaffold(
          backgroundColor: LoclColors.white,
          appBar: loclAppBar(title),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
            Padding(
              padding: const EdgeInsets.only(top: 12),
              // Material statt Container: sonst sieht man das Antippen der Zeilen nicht.
              child: Material(
                color: LoclColors.cream,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Column(children: build_(context)),
              ),
            ),
          ]),
        ),
      );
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
          Material(
            color: LoclColors.cream,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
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
        leading: DaleIcon(icon, color: LoclColors.ink),
        title: Text(title, style: LoclType.textStrong),
        subtitle: sub == null || sub!.isEmpty ? null : Text(sub!, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );
}

/// K21: Symbol + kurzer Satz, Details zum Aufklappen.
class _Explain extends StatelessWidget {
  const _Explain(this.icon, this.title, this.text, {this.short});
  final IconData icon;
  final String title;
  final String text;
  final String? short;
  @override
  Widget build(BuildContext context) {
    if (short == null) {
      return ListTile(
        leading: DaleIcon(icon, color: LoclColors.ink),
        title: Text(title, style: LoclType.textStrong),
        subtitle: Text(text, style: LoclType.meta.copyWith(height: 1.35)),
      );
    }
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        leading: DaleIcon(icon, color: LoclColors.ink),
        title: Text(short!, style: LoclType.textStrong),
        childrenPadding: const EdgeInsets.fromLTRB(72, 0, 16, 12),
        expandedAlignment: Alignment.centerLeft,
        children: [Text(text, style: LoclType.meta.copyWith(height: 1.35))],
      ),
    );
  }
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
            ? const SingleChildScrollView(child: SkeletonList(count: 5))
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
        subtitle: Text('Wir fragen kurz nach, wenn du bei deiner Aktivität oder bei deinen Connections ankommst. Ist aus, bis du es einschaltest.', style: LoclType.meta),
        value: _on ?? false,
        activeTrackColor: LoclColors.ink,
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

/// Schalter aus user_settings: Push-Kategorien oder "Wer darf mir schreiben".
class _PrefTiles extends StatefulWidget {
  const _PrefTiles({required this.push});
  final bool push;
  @override
  State<_PrefTiles> createState() => _PrefTilesState();
}

class _PrefTilesState extends State<_PrefTiles> {
  UserSettings? _s;

  static const _pushKinds = [
    ('messages', DaleIcons.chat, 'Nachrichten', 'Direktnachrichten und Anfragen'),
    ('activity', DaleIcons.walk, 'Aktivitäten', 'Wenn jemand bei deiner Aktivität dabei ist'),
    ('follows', Icons.person_add_alt_outlined, 'Connect-Anfragen', null),
    ('nearby', Icons.near_me_outlined, 'In der Nähe', 'Connections und Will-ich-hin-Orte, selten'),
    ('lists', Icons.bookmark_border_rounded, 'Gespeicherte Listen', 'Wenn neue Orte dazukommen'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final s = await context.store.api.mySettings();
      if (mounted) setState(() => _s = s);
    });
  }

  Future<void> _save(UserSettings n) async {
    final old = _s;
    setState(() => _s = n);
    try {
      await context.store.api.saveSettings(n);
    } catch (_) {
      if (!mounted) return;
      setState(() => _s = old);
      showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  Widget _hourPick(String label, int value, ValueChanged<int> onPick) => Builder(
        builder: (b) => OutlinedButton(
          style: OutlinedButton.styleFrom(shape: const StadiumBorder(), side: BorderSide(color: LoclColors.line)),
          onPressed: () async {
            final h = await showGlassSheet<int>(b,
                builder: (c) => SizedBox(
                      height: 320,
                      child: ListView(children: [
                        for (var i = 0; i < 24; i++)
                          ListTile(
                              title: Text('$i Uhr', style: LoclType.textStrong),
                              trailing: i == value ? const Icon(Icons.check_rounded) : null,
                              onTap: () => Navigator.pop(c, i)),
                      ]),
                    ));
            if (h != null) onPick(h);
          },
          child: Text('$label $value Uhr', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.ink)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (widget.push) {
      return Column(children: [
        for (final (k, icon, title, sub) in _pushKinds)
          SwitchListTile(
            secondary: DaleIcon(icon),
            title: Text(title, style: LoclType.textStrong),
            subtitle: sub == null ? null : Text(sub, style: LoclType.meta),
            value: s?.pushOn(k) ?? true,
            activeTrackColor: LoclColors.ink,
            onChanged: s == null ? null : (v) => _save(s.copyWith(push: {...s.push, k: v})),
          ),
        SwitchListTile(
          secondary: const Icon(Icons.bedtime_outlined),
          title: Text('Ruhezeit', style: LoclType.textStrong),
          subtitle: Text(s?.quiet == true ? 'Keine Mitteilungen von ${s!.quietStart} bis ${s.quietEnd} Uhr' : 'Aus', style: LoclType.meta),
          value: s?.quiet ?? false,
          activeTrackColor: LoclColors.ink,
          onChanged: s == null ? null : (v) => _save(v ? s.copyWith(quietStart: 23, quietEnd: 8) : s.copyWith(clearQuiet: true)),
        ),
        if (s?.quiet == true)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(children: [
              Expanded(child: _hourPick('Von', s!.quietStart!, (h) => _save(s.copyWith(quietStart: h)))),
              const SizedBox(width: 10),
              Expanded(child: _hourPick('Bis', s.quietEnd!, (h) => _save(s.copyWith(quietEnd: h)))),
            ]),
          ),
      ]);
    }
    return Column(children: [
      Builder(
        builder: (b) => ListTile(
          leading: const DaleIcon(DaleIcons.camera),
          title: Text('Wer sieht deine Momente?', style: LoclType.textStrong),
          subtitle: Text(s?.momentsFrom == 'friends' ? 'Nur Freunde' : 'Alle in der Nähe', style: LoclType.meta),
          trailing: const Icon(Icons.unfold_more_rounded),
          onTap: s == null
              ? null
              : () async {
                  final v = await showGlassMenu<String>(b, [
                    GlassMenuItem('all', Icons.public_rounded, 'Alle in der Nähe', selected: s.momentsFrom == 'all'),
                    GlassMenuItem('friends', DaleIcons.friends, 'Nur Freunde', selected: s.momentsFrom == 'friends'),
                  ]);
                  if (v != null && v != s.momentsFrom) await _save(s.copyWith(momentsFrom: v));
                },
        ),
      ),
      const _GenderTile(),
      Builder(
        builder: (b) => ListTile(
          leading: const Icon(Icons.mark_chat_unread_outlined),
          title: Text('Wer darf dir schreiben?', style: LoclType.textStrong),
          subtitle: Text(s?.dmFrom == 'friends' ? 'Nur Freunde' : 'Alle (Fremde nur als Anfrage)', style: LoclType.meta),
          trailing: const Icon(Icons.unfold_more_rounded),
          onTap: s == null
              ? null
              : () async {
                  final v = await showGlassMenu<String>(b, [
                    GlassMenuItem('all', Icons.public_rounded, 'Alle', selected: s.dmFrom == 'all'),
                    GlassMenuItem('friends', DaleIcons.friends, 'Nur Freunde', selected: s.dmFrom == 'friends'),
                  ]);
                  if (v != null && v != s.dmFrom) await _save(s.copyWith(dmFrom: v));
                },
        ),
      ),
      // People (Belal 16.12.): was andere über dich sehen und ob du vorgeschlagen wirst.
      for (final (icon, title, sub, value, make) in <(IconData, String, String, bool?, UserSettings Function(UserSettings, bool))>[
        (Icons.groups_outlined, 'Deine Connections zeigen', 'Andere sehen, wen ihr beide kennt.', s?.showPeople, (x, v) => x.copyWith(showPeople: v)),
        (Icons.waving_hand_outlined, 'In Vorschlägen zeigen', 'Du tauchst bei "Leute, die du kennen könntest" auf (höchstens 3 Leute am Tag).', s?.suggestMe, (x, v) => x.copyWith(suggestMe: v)),
        (Icons.place_outlined, 'Lieblingsspots teilen', 'Zeigt gemeinsame Lieblingsspots, nur wenn ihr beide das an habt. Nie Zeiten.', s?.shareSpots, (x, v) => x.copyWith(shareSpots: v)),
        (Icons.cake_outlined, 'Alter zeigen', 'Dein Alter neben deinem Namen.', s?.showAge, (x, v) => x.copyWith(showAge: v)),
      ])
        SwitchListTile(
          secondary: Icon(icon),
          title: Text(title, style: LoclType.textStrong),
          subtitle: Text(sub, style: LoclType.meta),
          value: value ?? false,
          activeTrackColor: LoclColors.ink,
          onChanged: s == null ? null : (v) => _save(make(s, v)),
        ),
    ]);
  }
}

/// Die Erklärtexte zur Privatsphäre, jetzt unter "Rechtliches".
class _PrivacyExplained extends StatelessWidget {
  const _PrivacyExplained();
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.white,
        appBar: loclAppBar('So schützt dale dich'),
        body: ListView(padding: const EdgeInsets.fromLTRB(8, 4, 8, 40), children: const [
          _Explain(Icons.public_rounded, 'Dein Profil',
              'Name, Nutzername, Profilbild und Kurzbeschreibung sieht jeder bei dale. Deine Listen sind öffentlich, wenn du sie teilst.', short: 'Name und Profilbild sieht jeder.'),
          _Explain(DaleIcons.camera, 'Deine Momente',
              'Deine Momente sehen alle in der Nähe. Unter Privatsphäre stellst du auf „Nur Freunde“ um. Nach 24 Stunden sind sie weg, löschen kannst du sie jederzeit.', short: 'Momente verschwinden nach 24 Stunden.'),
          _Explain(Icons.location_on_outlined, 'Dein Standort',
              'Wir nutzen ihn, um Spots in deiner Nähe zu finden und zu prüfen, ob du beim Posten wirklich vor Ort bist. Deine genaue Position sieht niemand. Teilst du deinen Standort mit deinen Connections, sehen nur sie ungefähr, in welcher Gegend du bist.', short: 'Deine genaue Position sieht niemand.'),
          _Explain(Icons.groups_2_outlined, 'Wer wo ist',
              'Andere sehen an einem Spot, wie viele Leute gerade da sind, und bis zu 5 Profilbilder. Namen sehen nur Freunde, also Leute, mit denen ihr euch gegenseitig folgt.', short: 'Namen am Spot sehen nur Freunde.'),
          _Explain(DaleIcons.chat, 'Nachrichten',
              'Direktnachrichten sehen nur du und die andere Person. Wer dir nicht folgt, kann dir nur eine Anfrage schicken. Gruppen-Chats sehen nur Mitglieder.', short: 'Nachrichten sehen nur ihr beide.'),
          _Explain(Icons.insights_outlined, 'Statistik',
              'Damit wir dale verbessern, sehen wir, welche Funktionen genutzt werden und wo Fehler auftreten, zum Beispiel „Aktivität gestartet“. Texte, Fotos und Orte sind nicht dabei. Es gibt keine Werbung und kein Tracking über andere Apps. Unter Privatsphäre schaltest du das ab.', short: 'Keine Werbung, kein Tracking über Apps.'),
        ]),
      );
}

/// Problem melden direkt in der App: Betreff, Beschreibung, Senden.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});
  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  static const _topics = [('bug', 'Fehler'), ('idea', 'Idee'), ('content', 'Inhalt melden'), ('other', 'Sonstiges')];
  String _topic = 'bug';
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_text.text.trim().length < 5) {
      showLoclSnack(context, 'Schreib bitte kurz, worum es geht.');
      return;
    }
    setState(() => _sending = true);
    try {
      await context.store.api.sendFeedback(_topic, _text.text, device: Theme.of(context).platform.name);
      if (!mounted) return;
      showLoclSnack(context, 'Danke! Wir haben deine Nachricht bekommen.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted)
        showLoclSnack(context, '$e'.contains('feedback_limit') ? 'Für heute sind es genug Nachrichten an uns. Morgen geht’s wieder.' : 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.white,
        appBar: loclAppBar('Problem melden'),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
          Text('Worum geht es?', style: LoclType.textStrong),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (k, l) in _topics) LoclChip(label: l, height: 36, selected: _topic == k, onTap: () => setState(() => _topic = k)),
          ]),
          const SizedBox(height: 18),
          TextField(
            controller: _text,
            maxLength: 2000,
            minLines: 6,
            maxLines: 12,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: loclInput('Beschreibung', hint: _topic == 'bug' ? 'Was hast du gemacht, und was ist passiert?' : null),
          ),
          const SizedBox(height: 16),
          LoclButton(label: _sending ? 'Sendet …' : 'Senden', expand: true, onPressed: _sending ? null : _send),
        ]),
      );
}

/// Geschlecht (privat, nur für "Nur für Frauen"-Gruppen). Nie öffentlich.
class _GenderTile extends StatefulWidget {
  const _GenderTile();
  @override
  State<_GenderTile> createState() => _GenderTileState();
}

class _GenderTileState extends State<_GenderTile> {
  String? _g;
  bool _loaded = false;
  static const _labels = {'female': 'Frau', 'male': 'Mann', 'diverse': 'Divers'};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final g = await context.store.api.myGender();
        if (mounted) setState(() => (_g = g, _loaded = true));
      } catch (_) {
        if (mounted) setState(() => _loaded = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Builder(
        builder: (b) => ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: Text('Geschlecht (privat)', style: LoclType.textStrong),
          subtitle: Text('${_labels[_g] ?? 'Keine Angabe'} · nur für Gruppen „Nur für Frauen“, nie sichtbar', style: LoclType.meta),
          trailing: const Icon(Icons.unfold_more_rounded),
          onTap: !_loaded
              ? null
              : () async {
                  final v = await showGlassMenu<String>(b, [
                    for (final e in _labels.entries) GlassMenuItem(e.key, DaleIcons.profile, e.value, selected: _g == e.key),
                  ]);
                  if (v == null || v == _g || !mounted) return;
                  try {
                    await context.store.api.setGender(v);
                    if (!mounted) return;
                    context.store.gender = v;
                    setState(() => _g = v);
                  } catch (e) {
                    if (mounted) showLoclSnack(context, errorText(e));
                  }
                },
        ),
      );
}
