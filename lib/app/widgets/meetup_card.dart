import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/interests.dart';
import '../routes.dart';
import 'auth_gate.dart';
import 'avatar_stack.dart';
import 'cards.dart';
import 'common.dart';
import 'trust_gate.dart';
import 'report_sheet.dart';
import 'spot_map.dart';
import 'invite.dart';
import 'package:share_plus/share_plus.dart';
import '../../config/app_config.dart';
import '../screens/meetup_chat_screen.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:typed_data';

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

/// Wann ein Gesuch ist: "Zeit offen", "Seit 18:00", "Um 18:00", "Morgen 18:00", "Sa 10:00".
String meetupWhen(LoclMeetup m, DateTime now) {
  final t = m.startsAt;
  if (t == null) return 'Zeit offen';
  if (!t.isAfter(now)) return 'Seit ${_hm(t)}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final d = day.difference(today).inDays;
  if (d == 0) return 'Um ${_hm(t)}';
  if (d == 1) return 'Morgen ${_hm(t)}';
  return '${_days[t.weekday - 1]} ${_hm(t)}';
}

/// Wo ein Gesuch ist: Spot-Name, Gruppe oder "Ort offen".
String meetupWhere(BuildContext context, LoclMeetup m) {
  final store = context.store;
  final s = m.spotId == null ? null : store.spot(m.spotId!);
  if (s != null && s.hasName) return s.name;
  if (m.groupId != null) {
    for (final g in [...store.myGroups, ...store.publicGroups]) {
      if (g.id == m.groupId) return g.name;
    }
  }
  return 'Ort offen';
}

/// Zeit und Ort in einer Zeile, ohne doppeltes "offen": "Um 18:00 · SPIN",
/// "Zeit offen · SPIN", "Um 18:00" oder "Zeit und Ort offen".
String meetupWhenWhere(BuildContext context, LoclMeetup m, {bool showSpot = true}) {
  final store = context.store;
  final hasTime = m.startsAt != null;
  final where = meetupWhere(context, m);
  final hasPlace = showSpot && where != 'Ort offen';
  if (!hasTime && !hasPlace) return showSpot ? 'Zeit und Ort offen' : 'Zeit offen';
  return [meetupWhen(m, store.now), if (hasPlace) where].join(' · ');
}

/// Gesuch-Text ohne vorangestellte Zeit und Ort ("heute 22:30 Call Soul, …"),
/// weil beides schon auf der Karte bzw. im Detail steht.
String meetupText(BuildContext context, LoclMeetup m) {
  var t = (m.note ?? '').trim();
  if (t.isEmpty) return '';
  final when = RegExp(r'^(heute|morgen|mo|di|mi|do|fr|sa|so)\.?\s+(ab\s+)?\d{1,2}([:.]\d{2})?(\s*uhr)?\s*', caseSensitive: false);
  final match = when.firstMatch(t);
  if (match != null) {
    var rest = t.substring(match.end);
    final where = meetupWhere(context, m);
    if (where != 'Ort offen' && rest.toLowerCase().startsWith(where.toLowerCase())) rest = rest.substring(where.length);
    rest = rest.replaceFirst(RegExp(r'^[\s,:;·-]+'), '');
    if (rest.length > 8) t = rest[0].toUpperCase() + rest.substring(1);
  }
  return t;
}

/// Mitmachen / Absagen (mit Anmelde- und Profil-Prüfung).
Future<void> toggleJoinMeetup(BuildContext context, LoclMeetup m, bool joined) => _toggleJoin(context, m, joined);

Future<void> _toggleJoin(BuildContext context, LoclMeetup m, bool joined) async {
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um mitzukommen.')) return;
  if (!context.mounted) return;
  if (!joined && !await ensureTrustProfile(context)) return;
  if (!context.mounted) return;
  HapticFeedback.lightImpact();
  try {
    await context.store.toggleMeetup(m);
    if (context.mounted && !joined) afterJoin(context, m);
  } catch (e) {
    if (context.mounted) showLoclSnack(context, errorText(e));
  }
}

/// Warum diese Aktivität für mich passt (eine Zeile, ehrlich, sonst null):
/// Freunde dabei > eigene Gruppe > gemeinsame Interessen.
String? meetupWhy(BuildContext context, LoclMeetup m) {
  final store = context.store;
  if (m.host.id == store.userId) return null;
  final fr = [m.host, ...m.joiners].where((p) => store.following.contains(p.id)).toList();
  if (fr.length == 1) return '${fr[0].firstName} ist dabei';
  if (fr.length > 1) return '${fr[0].firstName} und ${fr.length - 1} ${fr.length == 2 ? 'Freund' : 'Freunde'} dabei';
  if (m.groupId != null) {
    for (final g in store.myGroups) {
      if (g.id == m.groupId) return 'Aus deiner Gruppe ${g.name}';
    }
  }
  final common = meetupInterests(m).where(store.interests.contains).toList();
  if (common.isNotEmpty) return 'Passt zu ${common.first}';
  return null;
}

/// Text für eine Aktivität aus einem geteilten Link/Text: "Wer kommt mit?"
/// plus der Link, höchstens 140 Zeichen (Länge der Beschreibung).
String sharedNote(String shared) {
  final t = shared.trim();
  final note = 'Wer kommt mit? $t';
  return note.length > 140 ? note.substring(0, 140) : note;
}

/// Helle Farbe je Aktivität (immer dieselbe für dieselbe Aktivität).
Color activityColor(String? activity) {
  const colors = [LoclColors.lavender, LoclColors.butter, LoclColors.mintLight, LoclColors.ice, LoclColors.blush];
  final key = activity ?? 'Aktivität';
  var h = 0;
  for (final c in key.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return colors[h % colors.length];
}

/// Aktivitätskarte (Variante B, Belal 13.12.): helle Farbe je Aktivität,
/// oben klein Aktivität · Zeit, der Text groß wie ein Zitat, darunter wer,
/// wer dabei ist und "Bin dabei". Gleicher Aufbau im Karussell und breit.
class _ActCard extends StatelessWidget {
  const _ActCard({required this.meetup, required this.wide, required this.lines, this.showSpot = true});
  final LoclMeetup meetup;
  final bool wide;
  final int lines;
  final bool showSpot;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = meetup;
    final mine = m.host.id == store.userId;
    final joined = m.joiners.any((p) => p.id == store.userId);
    final people = [m.host, ...m.joiners];
    final text = meetupText(context, m);
    final when = meetupWhenWhere(context, m, showSpot: showSpot);
    final fs = wide ? 20.0 : 17.0;
    const ink = Color(0xFF111111);
    return Material(
      color: activityColor(m.activity),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => showMeetup(context, m),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            // Kopf: Ersteller klein links, daneben Aktivität und Zeit/Ort.
            Row(children: [
              personAvatarOf(m.host, size: 22),
              const SizedBox(width: 6),
              Text(mine ? 'Du' : m.host.firstName, style: LoclType.textStrong.copyWith(fontSize: 13, color: ink)),
              const SizedBox(width: 6),
              Expanded(
                child: Text('${m.activity ?? 'Aktivität'} · $when', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: ink.withValues(alpha: 0.6))),
              ),
            ]),
            const SizedBox(height: 10),
            SizedBox(
              height: wide ? null : textScaled(context, fs * 1.25 * lines + 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(text.isNotEmpty ? text : 'Wer kommt mit?',
                      maxLines: wide ? 4 : lines, overflow: TextOverflow.ellipsis,
                      style: LoclType.heading.copyWith(fontSize: fs, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: ink)),
                ),
                if (m.imageUrl != null) ...[
                  const SizedBox(width: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(width: 56, height: 56, child: NetImage(m.imageUrl!, fit: BoxFit.cover)),
                  ),
                ],
              ]),
            ),
            if (m.spotsLeft != null) ...[
              const SizedBox(height: 8),
              Text(m.isFull ? 'Voll' : m.spotsLeft! <= 2 ? 'Nur noch ${m.spotsLeft} frei' : 'Noch ${m.spotsLeft} Plätze frei',
                  style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: ink.withValues(alpha: m.isFull ? 0.45 : 0.75))),
            ],
            if ((wide ? meetupWhy(context, m) : null) case final why?) ...[
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.check_rounded, size: 15, color: ink),
                const SizedBox(width: 4),
                Expanded(child: Text(why, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: ink))),
              ]),
            ],
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AvatarStack(people: people, total: people.length, size: 24, max: 3, suffix: 'dabei', textColor: ink),
                ),
              ),
              if (!mine && m.isFull && !joined)
                Text('Voll', style: LoclType.button.copyWith(fontSize: 14, color: ink.withValues(alpha: 0.45)))
              else if (!mine)
                Material(
                  color: joined ? ink.withValues(alpha: 0.08) : LoclColors.pureWhite,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => _toggleJoin(context, m, joined),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      child: Text(joined ? 'Dabei 🙌' : 'Bin dabei', style: LoclType.button.copyWith(fontSize: 14, color: ink)),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Breite Aktivitätskarte (Community, Spot-Seite).
class MeetupCard extends StatelessWidget {
  const MeetupCard({super.key, required this.meetup, this.showSpot = true, this.width = 260});
  final LoclMeetup meetup;
  final bool showSpot;
  final double? width;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: _ActCard(meetup: meetup, wide: width == null, lines: 3, showSpot: showSpot),
      );
}

/// Kompakte Aktivitätskarte für Karussells.
class MeetupMini extends StatelessWidget {
  const MeetupMini({super.key, required this.meetup, this.width = 240, this.lines = 3});
  /// Zeilen für den Text (im Profil kompakt 1).
  final int lines;
  final LoclMeetup meetup;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(width: width, child: _ActCard(meetup: meetup, wide: false, lines: lines));
}

/// Nach einer Zusage: passende Community vorschlagen (gleiches Interesse).
void afterJoin(BuildContext context, LoclMeetup m) {
  final store = context.store;
  final g = store.groupForMeetup(m);
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  if (g == null || store.isMember(g.id)) {
    showLoclSnack(context, 'Du bist dabei 🙌 ${m.host.firstName} sieht, dass du kommst.');
    return;
  }
  messenger.showSnackBar(SnackBar(
    duration: const Duration(seconds: 6),
    content: Text('Du bist dabei 🙌 Lust auf die Gruppe „${g.name}“?'),
    action: SnackBarAction(label: 'Ansehen', onPressed: () => LoclRoutes.group(context, g)),
  ));
}

/// "Leute suchen" ohne vorher gewählten Spot (z. B. "+ Leute suchen" im Feed).
Future<bool> startMeetupAnywhere(BuildContext context, {LoclGroup? group}) => startMeetup(context, null, group: group);

/// Legt ein Gesuch an: Aktivität, Text, optional Ort, Zeit und Gruppe.
/// true, wenn es angelegt wurde.
Future<bool> startMeetup(BuildContext context, LoclSpot? spot, {LoclGroup? group, LoclEvent? event, String? note}) async {
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um eine Aktivität zu starten.')) return false;
  if (!context.mounted || !await ensureTrustProfile(context)) return false;
  if (!context.mounted) return false;
  final r = await Navigator.of(context).push<_Gesuch>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (c) => _GesuchSheet(spot: spot, group: group, event: event, note: note),
  ));
  if (r == null || !context.mounted) return false;
  try {
    await context.store.createMeetup(spotId: r.spot?.id, at: r.at, note: r.note, activity: r.activity, groupId: r.group?.id, eventId: event?.id,
        spotsNeeded: r.spotsNeeded, image: r.image);
    if (context.mounted) showLoclSnack(context, 'Deine Aktivität ist online. Wir sagen dir, wer mitmacht.');
    return true;
  } catch (e) {
    if (context.mounted) showLoclSnack(context, errorText(e));
    return false;
  }
}

class _Gesuch {
  const _Gesuch({this.activity, this.note, this.spot, this.at, this.group, this.spotsNeeded, this.image});
  final int? spotsNeeded;
  final List<int>? image;
  final String? activity;
  final String? note;
  final LoclSpot? spot;
  final DateTime? at;
  final LoclGroup? group;
}

class _GesuchSheet extends StatefulWidget {
  const _GesuchSheet({this.spot, this.group, this.event, this.note});
  /// Vorbelegter Text (z. B. aus "Teilen in dale").
  final String? note;
  final LoclSpot? spot;
  final LoclGroup? group;
  final LoclEvent? event;
  @override
  State<_GesuchSheet> createState() => _GesuchSheetState();
}

class _GesuchSheetState extends State<_GesuchSheet> {
  late final _note = TextEditingController(text: widget.note ?? '');
  String? _activity;
  LoclSpot? _spot;
  LoclGroup? _group;
  String _when = 'Offen';
  int? _need;
  Uint8List? _image;

  static const _needs = <(String, int?)>[('Egal', null), ('1', 1), ('2', 2), ('3', 3), ('4', 4), ('5+', 6), ('10+', 10)];

  Future<void> _pickImage() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, imageQuality: 82);
    if (f == null) return;
    final b = await f.readAsBytes();
    if (b.length > 8 * 1024 * 1024) return;
    if (mounted) setState(() => _image = b);
  }

  static const _whens = ['Offen', 'Jetzt', 'In 1 Std', 'Heute Abend', 'Morgen', 'Wochenende'];

  @override
  void initState() {
    super.initState();
    _spot = widget.spot;
    _group = widget.group;
    final e = widget.event;
    if (e != null) {
      _spot = context.store.spot(e.spotId) ?? _spot;
      _when = 'Zum Event';
      _note.text = 'Aktivität zu ${e.title} starten';
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  DateTime? _at() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_when) {
      'Zum Event' => widget.event?.start,
      'Jetzt' => now,
      'In 1 Std' => now.add(const Duration(hours: 1)),
      'Heute Abend' => now.hour >= 19 ? now.add(const Duration(minutes: 30)) : today.add(const Duration(hours: 19)),
      'Morgen' => today.add(const Duration(days: 1, hours: 18)),
      'Wochenende' => today.add(Duration(days: now.weekday >= DateTime.saturday ? 7 - now.weekday + 6 : DateTime.saturday - now.weekday, hours: 11)),
      _ => null,
    };
  }

  Future<void> _pickSpot() async {
    final store = context.store;
    final spots = store.namedNearby.where((s) => !s.isVenue).take(10).toList();
    final s = await showModalBottomSheet<LoclSpot>(
      context: context,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
          Text('Wo?', style: LoclType.heading),
          if (spots.isEmpty) Text('Wir finden gerade keine Orte in deiner Nähe.', style: LoclType.text),
          for (final s in spots)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: Text(s.name, style: LoclType.textStrong),
              subtitle: Text('${s.categoryLabel} · ${s.distanceText}', style: LoclType.meta),
              onTap: () => Navigator.pop(c, s),
            ),
        ]),
      ),
    );
    if (s != null && mounted) setState(() => _spot = s);
  }

  Widget _label(String t, [String? hint]) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: LoclType.textStrong.copyWith(fontSize: 16)),
          if (hint != null) Text(hint, style: LoclType.meta),
        ]),
      );

  Widget _row(IconData icon, String title, String value, VoidCallback onTap, {VoidCallback? onClear}) => Material(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              Icon(icon, size: 20, color: LoclColors.ink),
              const SizedBox(width: 10),
              Text(title, style: LoclType.text),
              const SizedBox(width: 10),
              Expanded(child: Text(value, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong)),
              if (onClear != null)
                GestureDetector(onTap: onClear, child: const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.close_rounded, size: 18)))
              else
                const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        ),
      );

  Future<void> _pickGroup(List<LoclGroup> groups) async {
    final g = await showModalBottomSheet<LoclGroup>(
      context: context,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
          Text('In welcher Gruppe?', style: LoclType.heading),
          for (final g in groups)
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.groups_outlined), title: Text(g.name, style: LoclType.textStrong), onTap: () => Navigator.pop(c, g)),
        ]),
      ),
    );
    if (g != null && mounted) setState(() => _group = g);
  }

  @override
  Widget build(BuildContext context) {
    final groups = context.store.myGroups;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar(widget.event != null ? 'Aktivität starten' : 'Aktivität starten'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            widget.event != null
                ? 'Finde Leute für ${widget.event!.title}.'
                : 'Z. B. Tennispartner, Laufgruppe oder jemand fürs Konzert. Ort und Zeit kannst du offen lassen.',
            style: LoclType.meta.copyWith(fontSize: 14),
          ),
          _label('1. Wofür?'),
          // Kompaktes Raster mit Symbolen statt langer Liste untereinander.
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.05,
            children: [
              for (final a in meetupActivities)
                GestureDetector(
                  onTap: () => setState(() => _activity = _activity == a ? null : a),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    decoration: BoxDecoration(
                      color: _activity == a ? LoclColors.pink : LoclColors.lilac,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(activityIcon(a), size: 24, color: _activity == a ? LoclColors.pureWhite : LoclColors.pink),
                      const SizedBox(height: 4),
                      Text(a, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: _activity == a ? LoclColors.pureWhite : LoclColors.ink)),
                    ]),
                  ),
                ),
            ],
          ),
          _label('2. Was hast du vor?'),
          TextField(controller: _note, maxLength: 140, maxLines: 5, minLines: 3, keyboardType: TextInputType.multiline, decoration: loclInput('Beschreibung', hint: 'z. B. Suche Tennispartner, mittleres Niveau')),
          _label('3. Wie viele suchst du?', 'Wenn alle Plätze weg sind, ist die Aktivität voll'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final n in _needs) LoclChip(label: n.$1, height: 34, selected: _need == n.$2, onTap: () => setState(() => _need = n.$2)),
          ]),
          _label('4. Foto', 'Optional'),
          if (_image == null)
            _row(Icons.add_photo_alternate_outlined, 'Foto', 'Hinzufügen', _pickImage)
          else
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(_image!, height: 160, width: double.infinity, fit: BoxFit.cover)),
              Positioned(
                top: 8, right: 8,
                child: GestureDetector(
                  onTap: () => setState(() => _image = null),
                  child: const CircleAvatar(radius: 15, backgroundColor: Colors.black54, child: Icon(Icons.close_rounded, size: 18, color: Colors.white)),
                ),
              ),
            ]),
          _label('5. Wo?', 'Optional'),
          _row(Icons.place_outlined, 'Ort', _spot?.name ?? 'Offen', _pickSpot, onClear: _spot == null ? null : () => setState(() => _spot = null)),
          _label('6. Wann?', 'Optional'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final w in [if (widget.event != null) 'Zum Event', ..._whens]) LoclChip(label: w, height: 34, selected: _when == w, onTap: () => setState(() => _when = w)),
          ]),
          if (groups.isNotEmpty) ...[
            _label('7. In einer Gruppe zeigen?', 'Optional'),
            _row(Icons.groups_outlined, 'Gruppe', _group?.name ?? 'Keine', () => _pickGroup(groups.take(20).toList()),
                onClear: _group == null ? null : () => setState(() => _group = null)),
          ],
          const SizedBox(height: 16),
          Text(
            _spot != null
                ? 'Erscheint auf der Karte bei ${_spot!.name}.'
                : 'Ohne Ort erscheint es im Feed in deiner Gegend${_group != null ? ' und in ${_group!.name}' : ' und in passenden Gruppen'}.',
            style: LoclType.meta,
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 12),
        child: LoclButton(
          label: 'Aktivität posten',
          expand: true,
          onPressed: () => Navigator.pop(
            context,
            _Gesuch(activity: _activity, note: _note.text, spot: _spot, at: _at(), group: _group, spotsNeeded: _need, image: _image),
          ),
        ),
      ),
    );
  }
}

/// Das "Inserat" eines Treffens: wer, wann, wo, was, wer schon dabei ist.
Future<void> showMeetup(BuildContext context, LoclMeetup m) => showGlassSheet(
      context,
      builder: (c) => ListenableBuilder(
        listenable: context.store,
        builder: (c, _) {
          final store = context.store;
          final spot = m.spotId == null ? null : store.spot(m.spotId!);
          final mine = m.host.id == store.userId;
          final joined = m.joiners.any((p) => p.id == store.userId);
          final t = m.startsAt;
          final cover = spot == null ? null : store.coverFor(spot);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  GestureDetector(onTap: () => LoclRoutes.person(context, m.host), child: personAvatarOf(m.host, size: 54)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(mine ? 'Deine Aktivität' : m.host.name, style: LoclType.heading.copyWith(fontSize: 22)),
                      Text(
                          [
                            if (m.activity != null) m.activity!,
                            t == null ? 'Zeit offen' : '${meetupWhen(m, store.now)} · bis ${_hm(t.add(const Duration(hours: 3)))}',
                            if (spot == null && meetupWhere(context, m) != 'Ort offen') meetupWhere(context, m),
                          ].join(' · '),
                          style: LoclType.meta.copyWith(fontSize: 14)),
                    ]),
                  ),
                ]),
                if (m.note != null) ...[
                  const SizedBox(height: 14),
                  // Der Text der Person als Zitat, ruhig in Schwarz (max. 140 Zeichen).
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
                    decoration: BoxDecoration(border: Border(left: BorderSide(color: LoclColors.ink, width: 3))),
                    child: Text('„${m.note!}“', style: LoclType.text.copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: LoclColors.ink)),
                  ),
                ],
                if (m.imageUrl != null) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(height: 200, width: double.infinity, child: NetImage(m.imageUrl!, fit: BoxFit.cover)),
                  ),
                ],
                if (spot != null && spot.lat != null && spot.lng != null) ...[
                  const SizedBox(height: 14),
                  // Das Gesuch auf der Karte markiert, nicht nur als Link.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                      height: 170,
                      child: SpotMap(
                        spots: [spot],
                        center: (spot.lat!, spot.lng!),
                        focus: spot.id,
                        padding: const EdgeInsets.only(top: 40),
                        maxPins: 1,
                        me: store.me,
                        myPosition: store.hasLocation ? (store.lat, store.lng) : null,
                        pins: {
                          spot.id: SpotPinData(
                            image: cover,
                            friends: [m.host, ...m.joiners].where((p) => p.id != store.userId).take(2).toList(),
                            count: 1 + m.joiners.length,
                            badge: m.activity ?? 'Aktivität',
                            badgeLive: true,
                          ),
                        },
                        onSpotTap: (s) => LoclRoutes.spot(context, s),
                      ),
                    ),
                  ),
                ],
                if (spot != null) ...[
                  const SizedBox(height: 10),
                  SoftCard(
                    padding: const EdgeInsets.all(10),
                    onTap: () => LoclRoutes.spot(context, spot),
                    child: Row(children: [
                      Container(
                        width: 56, height: 56, clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: spotTileColor, borderRadius: BorderRadius.circular(14)),
                        child: cover != null ? NetImage(cover, fit: BoxFit.cover) : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(spot.name, style: LoclType.textStrong),
                          Text(spot.meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                    [
                      m.joiners.isEmpty ? 'Noch niemand dabei' : '${m.joiners.length} kommen mit',
                      if (m.spotsLeft != null) m.isFull ? 'Voll' : m.spotsLeft == 1 ? 'noch 1 Platz frei' : 'noch ${m.spotsLeft} Plätze frei',
                    ].join(' · '),
                    style: LoclType.textStrong),
                if (m.interested.isNotEmpty)
                  Text('${m.interested.length} interessiert', style: LoclType.meta),
                if (m.joiners.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  AvatarStack(
                    people: m.joiners,
                    size: 38,
                    suffix: 'Alle ansehen',
                    onTap: () => showPeopleSheet(context, title: 'Kommen mit', people: [m.host, ...m.joiners]),
                  ),
                ],
                const SizedBox(height: 6),
                Row(children: [
                  // Sicherheitstipps als kleines Popover hinter dem ⓘ statt als Kasten.
                  Tooltip(
                    triggerMode: TooltipTriggerMode.tap,
                    showDuration: const Duration(seconds: 6),
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: LoclColors.ink, borderRadius: BorderRadius.circular(14)),
                    textStyle: LoclType.meta.copyWith(color: LoclColors.pureWhite, fontSize: 13),
                    message: 'Triff dich nur an öffentlichen Orten, sag jemandem Bescheid, wo du bist, und geh, wenn sich etwas falsch anfühlt.',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: LoclColors.grey),
                        const SizedBox(width: 6),
                        Text('Sicher treffen', style: LoclType.meta.copyWith(fontSize: 13)),
                      ]),
                    ),
                  ),
                  const Spacer(),
                  if (!mine)
                    TextButton.icon(
                      onPressed: () => reportContent(context, type: 'meetup', id: m.id, what: 'Aktivität'),
                      icon: Icon(Icons.flag_outlined, size: 18, color: LoclColors.grey),
                      label: Text('Melden', style: LoclType.meta.copyWith(fontSize: 13)),
                    ),
                ]),
                const SizedBox(height: 8),
                // Dabei: Chat, "Ich bin da" rund um die Startzeit, Teilen.
                if (mine || joined) ...[
                  Row(children: [
                    Expanded(
                      child: LoclButton(
                        label: 'Chat', icon: Icons.chat_bubble_outline_rounded, variant: LoclButtonVariant.soft, expand: true,
                        onPressed: () => MeetupChatScreen.open(context, m),
                      ),
                    ),
                    if (!mine && _arrivalWindow(m, store.now)) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: LoclButton(
                          label: _arrived.contains(m.id) ? 'Bin da ✓' : 'Ich bin da',
                          icon: Icons.where_to_vote_outlined,
                          variant: _arrived.contains(m.id) ? LoclButtonVariant.success : LoclButtonVariant.primary,
                          expand: true,
                          onPressed: _arrived.contains(m.id)
                              ? null
                              : () async {
                                  HapticFeedback.mediumImpact();
                                  try {
                                    await store.api.setArrived(m.id);
                                    _arrived.add(m.id);
                                    await store.api.sendMeetupMessage(m.id, '📍 Bin da!');
                                    store.touch();
                                  } catch (e) {
                                    if (context.mounted) showLoclSnack(context, errorText(e));
                                  }
                                },
                        ),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 8),
                ],
                LoclButton(
                  label: 'Per WhatsApp & Co. teilen', icon: Icons.ios_share_rounded, variant: LoclButtonVariant.soft, expand: true,
                  onPressed: () => shareMeetup(context, m),
                ),
                const SizedBox(height: 8),
                if (!mine) ...[
                  Row(children: [
                    Expanded(
                      child: LoclButton(
                        label: 'Interessiert', expand: true,
                        icon: store.interestedMeetup(m) ? Icons.star_rounded : Icons.star_outline_rounded,
                        variant: LoclButtonVariant.soft,
                        onPressed: () async {
                          if (!await ensureSignedIn(context, reason: 'Melde dich an, um mitzukommen.')) return;
                          HapticFeedback.lightImpact();
                          try {
                            await store.toggleMeetupInterest(m);
                          } catch (e) {
                            if (context.mounted) showLoclSnack(context, errorText(e));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LoclButton(
                        label: joined ? 'Bin dabei ✓' : m.isFull ? 'Voll' : 'Bin dabei', expand: true,
                        variant: joined ? LoclButtonVariant.success : LoclButtonVariant.primary,
                        onPressed: !joined && m.isFull ? null : () async {
                          if (!await ensureSignedIn(context, reason: 'Melde dich an, um mitzukommen.')) return;
                          if (!joined && context.mounted && !await ensureTrustProfile(context)) return;
                          HapticFeedback.lightImpact();
                          try {
                            await store.toggleMeetup(m);
                            if (context.mounted && !joined) afterJoin(context, m);
                          } catch (e) {
                            if (context.mounted) showLoclSnack(context, errorText(e));
                          }
                        },
                      ),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    TextButton.icon(
                      onPressed: () async {
                        if (!await ensureSignedIn(context, reason: 'Melde dich an, um zu schreiben.')) return;
                        if (context.mounted) LoclRoutes.dm(context, m.host);
                      },
                      icon: Icon(Icons.chat_bubble_outline_rounded, size: 18, color: LoclColors.ink),
                      label: Text('Nachricht', style: LoclType.textStrong.copyWith(fontSize: 14)),
                    ),
                    if (spot != null)
                      TextButton.icon(
                        onPressed: () => inviteFriends(context, spot, what: m.activity ?? 'Aktivität', at: m.startsAt),
                        icon: Icon(Icons.send_rounded, size: 18, color: LoclColors.ink),
                        label: Text('Freunde einladen', style: LoclType.textStrong.copyWith(fontSize: 14)),
                      ),
                  ]),
                ] else if (spot != null)
                  LoclButton(
                    label: 'Freunde einladen', icon: Icons.send_rounded, variant: LoclButtonVariant.soft, expand: true,
                    onPressed: () => inviteFriends(context, spot, what: m.activity ?? 'Aktivität', at: m.startsAt),
                  ),
              ]),
            ),
          );
        },
      ),
    );

/// Symbol je Aktivität (Raster beim Starten).
IconData activityIcon(String a) => switch (a) {
      'Tennis' || 'Padel' => Icons.sports_tennis_rounded,
      'Laufen' => Icons.directions_run_rounded,
      'Fitness' => Icons.fitness_center_rounded,
      'Bouldern' => Icons.terrain_rounded,
      'Fußball' => Icons.sports_soccer_rounded,
      'Tanzen' => Icons.nightlife_rounded,
      'Yoga' => Icons.self_improvement_rounded,
      'Brettspiele' => Icons.casino_rounded,
      'Ausgehen' => Icons.local_bar_rounded,
      'Kaffee' => Icons.local_cafe_rounded,
      _ => Icons.auto_awesome_rounded,
    };


final _arrived = <String>{};

/// "Ich bin da" ab 30 Min vor bis 3 Std nach Start.
bool _arrivalWindow(LoclMeetup m, DateTime now) {
  final t = m.startsAt;
  if (t == null) return false;
  final d = now.difference(t).inMinutes;
  return d >= -30 && d <= 180;
}

/// Link zu einer Aktivität. Mit eigener Domain zeigt er eine Vorschau (OG-Bild),
/// bis dahin ist er ein Platzhalter.
String meetupLink(LoclMeetup m) => '${AppConfig.legalBaseUrl}/a/${m.id}';

/// Aktivität teilen (WhatsApp, iMessage, Instagram ...).
Future<void> shareMeetup(BuildContext context, LoclMeetup m) {
  final what = m.activity ?? 'eine Aktivität';
  final when = meetupWhenWhere(context, m);
  return SharePlus.instance.share(ShareParams(text: 'Kommst du mit? $what · $when\nAuf dale: ${meetupLink(m)}'));
}
