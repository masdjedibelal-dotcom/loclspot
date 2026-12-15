import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/interests.dart';
import '../data/push.dart';
import '../data/live_now.dart' show walkText;
import '../routes.dart';
import 'auth_gate.dart';
import 'avatar_stack.dart';
import 'cards.dart';
import 'common.dart';
import 'detail_parts.dart';
import 'trust_gate.dart';
import 'report_sheet.dart';
import 'invite.dart';
import 'meetup_share.dart';
import 'when_picker.dart';
import '../../config/app_config.dart';
import '../screens/meetup_chat_screen.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:typed_data';

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

/// K25: ein Zeitformat überall: "jetzt", "in 20 Min." (unter 1 Std.),
/// "heute 19:00", "morgen 19:00", "Sa 10:00", sonst "Zeit offen".
String meetupWhen(LoclMeetup m, DateTime now) {
  final t = m.startsAt;
  if (t == null) return 'Zeit offen';
  return whenText(t, now);
}

/// Das gleiche Format für jede Startzeit (auch Events, Ticker).
String whenText(DateTime t, DateTime now) {
  if (!t.isAfter(now)) return 'jetzt';
  final mins = t.difference(now).inMinutes;
  if (mins < 60) return 'in ${mins < 1 ? 1 : mins} Min.';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final d = day.difference(today).inDays;
  if (d == 0) return 'heute ${_hm(t)}';
  if (d == 1) return 'morgen ${_hm(t)}';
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

/// Zeit und Ort in einer Zeile, ohne doppeltes "offen": "heute 18:00 · SPIN",
/// "Zeit offen · SPIN", "heute 18:00" oder "Zeit und Ort offen".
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
  // Ohne Text: Art der Aktivität oder "Treffen bei X", nie eine leere Karte.
  if (t.isEmpty) {
    if ((m.activity ?? '').trim().isNotEmpty) return m.activity!.trim();
    final where = meetupWhere(context, m);
    return where == 'Ort offen' ? 'Wer kommt mit?' : 'Treffen bei $where';
  }
  // Belal 14.12.: Zeitangaben vorne raus ("nächsten Samstag 10 Uhr …",
  // "Dienstag 7 Uhr …", "heute 22:30 …"), sie stehen schon im Zeit-Schild.
  const day = r'(übermorgen|heute|morgen|montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag|mo|di|mi|do|fr|sa|so)(?![a-zäöüß])';
  final when = RegExp(
      r'^((am|diesen|nächsten|naechsten|kommenden|jeden)\s+)?' + day +
          r'\.?(\s+(früh|morgen|vormittag|mittag|nachmittag|abend|nacht))?(\s*,)?(\s+(ab|um|gegen)?\s*\d{1,2}([:.]\d{2})?(\s*uhr)?)?\s*[,:;·-]?\s*',
      caseSensitive: false);
  final match = when.firstMatch(t);
  if (match != null && match.end > 0) {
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

Future<void> _decideRequest(BuildContext context, LoclMeetup m, LoclPerson p, bool accept) async {
  HapticFeedback.selectionClick();
  try {
    await context.store.decideRequest(m, p, accept);
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
  }
}

/// Text des Mitmach-Knopfs: bei "Ich wähle aus" Anfragen / Angefragt.
String joinLabel(BuildContext context, LoclMeetup m, bool joined) {
  if (joined) return 'Dabei ✓';
  if (!m.picks) return 'Bin dabei';
  final store = context.store;
  if (store.declinedMeetup(m)) return 'Abgelehnt';
  return store.requestedMeetup(m) ? 'Angefragt' : 'Anfragen';
}

Future<void> _toggleJoin(BuildContext context, LoclMeetup m, bool joined) async {
  if (context.store.declinedMeetup(m) && !joined) return;
  final pending = context.store.requestedMeetup(m);
  if (!await ensureSignedIn(context)) return;
  if (!context.mounted) return;
  if (!joined && !pending && !await ensureTrustProfile(context)) return;
  if (!context.mounted) return;
  HapticFeedback.lightImpact();
  try {
    await context.store.toggleMeetup(m);
    if (!context.mounted || joined || pending) return;
    if (m.picks) {
      showLoclSnack(context, 'Anfrage gesendet. ${m.host.firstName} sagt dir Bescheid.');
    } else {
      afterJoin(context, m);
    }
  } catch (e) {
    if (context.mounted) showLoclSnack(context, errorText(e));
  }
}

/// Warum diese Aktivität für mich passt (eine Zeile, ehrlich, sonst null):
/// Freunde dabei > eigene Gruppe > gemeinsame Interessen.
String? meetupWhy(BuildContext context, LoclMeetup m) {
  final store = context.store;
  if (m.host.id == store.userId) return null;
  // Nur Mitmachende: der Ersteller steht schon oben auf der Karte ("Noah ist dabei" bei Noahs eigener Aktivität ist doppelt).
  final fr = m.joiners.where((p) => p.id != m.host.id && store.following.contains(p.id)).toList();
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
/// Fläche in Aktivitätsfarbe, im Dunkelmodus abgedunkelt (helle Pastellflächen
/// stachen dort heraus, Simulator-Test 14.12.). Schrift darauf: LoclColors.ink.
Color activitySurface(String? activity, {double lighten = 0}) {
  final c = activityColor(activity);
  if (LoclColors.dark) return Color.lerp(c, const Color(0xFF1A1A1A), 0.8)!;
  return lighten > 0 ? Color.lerp(c, Colors.white, lighten)! : c;
}

Color activityColor(String? activity) {
  final colors = [LoclColors.lavender, LoclColors.butter, LoclColors.mintLight, LoclColors.ice, LoclColors.blush];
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
    final fs = wide ? 20.0 : 17.0;
    final ink = LoclColors.ink;
    // Belal 14.12.: Karten weiß, Farbe nur noch im Bild-/Symbolfeld.
    return Material(
      color: LoclColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: LoclColors.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => showMeetup(context, m),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            // Entwurf (Feed, breit): Bildfläche oben mit Ersteller-Pille und
            // schwarzem Zeit-Badge, großes Symbol oder Foto der Aktivität.
            if (wide) ...[
              _ActHero(m: m, mine: mine),
              const SizedBox(height: 12),
            ] else
              Row(children: [
                personAvatarOf(m.host, size: 22),
                const SizedBox(width: 6),
                Text(mine ? 'Du' : m.host.firstName, style: LoclType.textStrong.copyWith(fontSize: 13, color: ink)),
                const SizedBox(width: 6),
                // Belal 13.12.: Symbole statt Text – Art als Icon, Uhr + Zeit, Pin + Ort.
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(color: activityColor(m.activity), shape: BoxShape.circle),
                  child: Icon(activityIcon(m.activity ?? ''), size: 13, color: ink.withValues(alpha: 0.7)),
                ),
                const SizedBox(width: 8),
                Expanded(child: _metaIcons(context, m, showSpot, ink.withValues(alpha: 0.6))),
              ]),
            const SizedBox(height: 10),
            SizedBox(
              height: wide ? null : textScaled(context, fs * 1.25 * lines + 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(text.isNotEmpty ? text : 'Wer kommt mit?',
                      maxLines: wide ? 3 : lines,
                      overflow: TextOverflow.ellipsis,
                      style: LoclType.heading.copyWith(fontSize: fs, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: ink)),
                ),
                if (m.imageUrl != null && !wide) ...[
                  const SizedBox(width: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(width: 56, height: 56, child: NetImage(m.imageUrl!, fit: BoxFit.cover)),
                  ),
                ],
              ]),
            ),
            if (wide) ...[
              const SizedBox(height: 8),
              _metaIcons(context, m, showSpot, ink.withValues(alpha: 0.6)),
            ],
            // K2: ein Grund-Chip mit Symbol statt Satz.
            if ((wide ? meetupWhy(context, m) : null) case final why?) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(why.contains('dabei') ? Icons.people_alt_rounded : why.startsWith('Aus') ? Icons.groups_rounded : Icons.favorite_rounded,
                      size: 13, color: ink),
                  const SizedBox(width: 4),
                  Flexible(
                      child: Text(why.replaceFirst('Passt zu ', ''),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: ink))),
                ]),
              ),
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
                  color: joined ? ink.withValues(alpha: 0.08) : LoclColors.cream,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => _toggleJoin(context, m, joined),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      child: joinPop(joined, Text(joinLabel(context, m, joined), style: LoclType.button.copyWith(fontSize: 14, color: ink))),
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

/// Halbe Kachel für das Home (Belal 14.12.: zwei Aktivitäten nebeneinander
/// statt einer großen Karte): Bild mit Zeit, Titel, wer dabei ist, Knopf.
class MeetupTile extends StatelessWidget {
  const MeetupTile({super.key, required this.meetup});
  final LoclMeetup meetup;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = meetup;
    final mine = m.host.id == store.userId;
    final joined = m.joiners.any((p) => p.id == store.userId);
    final people = [m.host, ...m.joiners];
    final base = activityColor(m.activity);
    final deep = Color.lerp(base, const Color(0xFF111111), 0.55)!;
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final img = m.imageUrl ?? (spot == null ? null : store.coverFor(spot));
    if (img == null && spot != null) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers([spot]));
    final text = meetupText(context, m);
    final ink = LoclColors.ink;
    // Belal 14.12.: unten weiß statt farbig, Farbe nur noch im Bildfeld.
    return Material(
      color: LoclColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: LoclColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showMeetup(context, m),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: textScaled(context, 96),
            child: Stack(fit: StackFit.expand, children: [
              Container(
                color: Color.lerp(base, Colors.white, 0.25),
                alignment: Alignment.center,
                child: Icon(activityIcon(m.activity ?? ''), size: 42, color: deep),
              ),
              if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(9)),
                  child: Text(m.startsAt == null ? 'offen' : meetupWhen(m, store.now),
                      style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Bis 3 Zeilen, damit Titel selten abgeschnitten sind.
              SizedBox(
                height: textScaled(context, 54),
                child: Text(text.isNotEmpty ? text : (m.activity ?? 'Wer kommt mit?'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.heading.copyWith(fontSize: 14, height: 1.25, fontWeight: FontWeight.w800, color: ink)),
              ),
              const SizedBox(height: 6),
              AvatarStack(people: people, total: people.length, size: 20, max: 3, suffix: 'dabei', textColor: ink),
              const SizedBox(height: 8),
              if (mine)
                Container(
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: ink.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
                  child: Text('Deine', style: LoclType.button.copyWith(fontSize: 13, color: ink)),
                )
              else if (m.isFull && !joined)
                Container(
                  height: 32,
                  alignment: Alignment.center,
                  child: Text('Voll', style: LoclType.button.copyWith(fontSize: 13, color: ink.withValues(alpha: 0.45))),
                )
              else
                Material(
                  color: joined ? ink.withValues(alpha: 0.08) : LoclColors.cream,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => _toggleJoin(context, m, joined),
                    child: Container(
                      height: 32,
                      alignment: Alignment.center,
                      child: joinPop(joined, Text(joinLabel(context, m, joined), style: LoclType.button.copyWith(fontSize: 13, color: ink))),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Belal 14.12.: Aktivitäten überall gleich. Auf Übersichten (Home, Spot,
/// Event, Gruppe) höchstens 5 Karten als Wischreihe, danach "Alle".
/// Auf "Alle"-Seiten dieselbe [MeetupTile] zweispaltig.
class MeetupRow extends StatelessWidget {
  const MeetupRow({super.key, required this.meetups, this.padding = const EdgeInsets.symmetric(horizontal: 16), this.onAll});
  final List<LoclMeetup> meetups;
  final EdgeInsets padding;

  /// Ab 6 Aktivitäten eine letzte Kachel "Alle ansehen".
  final VoidCallback? onAll;

  static const width = 176.0;

  @override
  Widget build(BuildContext context) {
    final shown = meetups.take(5).toList();
    final more = onAll != null && meetups.length > 5;
    return SizedBox(
      height: textScaled(context, 150) + 98,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: padding,
        itemCount: shown.length + (more ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => SizedBox(
          width: width,
          child: i < shown.length
              ? MeetupTile(meetup: shown[i])
              : MoreTile(icon: Icons.arrow_forward_rounded, label: 'Alle ${meetups.length}', sub: 'ansehen', onTap: onAll!),
        ),
      ),
    );
  }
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
  // K23: Bestätigung durch den umspringenden Knopf + Vibration, keine Meldung.
  HapticFeedback.mediumImpact();
  // K17: Mitteilungen erst jetzt erfragen, wenn klar ist, wofür.
  PushService.askAfterJoin();
  if (g == null || store.isMember(g.id)) return;
  messenger.showSnackBar(SnackBar(
    duration: const Duration(seconds: 6),
    // Mit Knopf bliebe die Leiste sonst stehen, bis man sie wegwischt, und
    // verdeckt die Tab-Leiste (Simulator-Test 14.12.).
    persist: false,
    content: Text('Lust auf die Gruppe „${g.name}“?'),
    action: SnackBarAction(label: 'Ansehen', onPressed: () => LoclRoutes.group(context, g)),
  ));
}

/// "Leute suchen" ohne vorher gewählten Spot (z. B. "+ Leute suchen" im Feed).
Future<bool> startMeetupAnywhere(BuildContext context, {LoclGroup? group}) => startMeetup(context, null, group: group);

/// Startet eine Aktivität: Aktivität, Text, optional Ort, Zeit und Gruppe.
/// true, wenn es angelegt wurde.
Future<bool> startMeetup(BuildContext context, LoclSpot? spot, {LoclGroup? group, LoclEvent? event, String? note, String? activity}) async {
  if (!await ensureSignedIn(context)) return false;
  if (!context.mounted || !await ensureTrustProfile(context)) return false;
  if (!context.mounted) return false;
  final r = await Navigator.of(context).push<_Gesuch>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (c) => _GesuchSheet(spot: spot, group: group, event: event, note: note, activity: activity),
  ));
  if (r == null || !context.mounted) return false;
  try {
    await context.store.createMeetup(
        spotId: r.spot?.id, at: r.at, note: r.note, activity: r.activity, groupId: r.group?.id, eventId: event?.id, spotsNeeded: r.spotsNeeded, image: r.image, picks: r.picks);
    HapticFeedback.mediumImpact();
    PushService.askAfterJoin(); // damit wir sagen können, wer mitkommt
    return true;
  } catch (e) {
    if (context.mounted) showLoclSnack(context, errorText(e));
    return false;
  }
}

class _Gesuch {
  const _Gesuch({this.activity, this.note, this.spot, this.at, this.group, this.spotsNeeded, this.image, this.picks = false});
  final int? spotsNeeded;

  /// "Ich wähle aus": Leute fragen an, der Ersteller nimmt an.
  final bool picks;
  final List<int>? image;
  final String? activity;
  final String? note;
  final LoclSpot? spot;
  final DateTime? at;
  final LoclGroup? group;
}

/// Passende Aktivität zum Ort vorschlagen (Boulderhalle -> Bouldern, Bar ->
/// Ausgehen ...). Null, wenn der Ort nichts Eindeutiges hergibt.
String? activityForSpot(LoclSpot s) {
  final t = '${s.info?.type ?? ''} ${s.info?.typeLabel ?? ''} ${s.name}'.toLowerCase();
  bool has(List<String> w) => w.any(t.contains);
  if (has(['boulder', 'kletter', 'climb'])) return 'Bouldern';
  if (has(['padel'])) return 'Padel';
  if (has(['tennis'])) return 'Tennis';
  if (has(['yoga'])) return 'Yoga';
  if (has(['fitness', 'gym'])) return 'Fitness';
  if (has(['fußball', 'fussball', 'soccer', 'bolzplatz'])) return 'Fußball';
  if (has(['tanz', 'dance', 'salsa'])) return 'Tanzen';
  if (has(['spiele', 'board_game', 'brettspiel'])) return 'Brettspiele';
  if (has(['cafe', 'café', 'coffee', 'kaffee', 'bakery'])) return 'Kaffee';
  if (has(['bar', 'pub', 'night_club', 'biergarten', 'beer', 'wine', 'kneipe'])) return 'Ausgehen';
  return null;
}

/// Nur für Tests: das Formular "Aktivität starten" ohne Login-Prüfung.
@visibleForTesting
Widget meetupFormForTest({LoclEvent? event}) => _GesuchSheet(event: event);

class _GesuchSheet extends StatefulWidget {
  const _GesuchSheet({this.spot, this.group, this.event, this.note, this.activity});

  /// Vorbelegte Aktivität (z. B. "Nochmal treffen").
  final String? activity;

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
  // Belal 15.12.: nichts vorbelegen, die Uhrzeit wird bewusst gewählt.
  WhenValue _when = WhenValue.unset;
  final _scroll = ScrollController();
  final _whatKey = GlobalKey();
  final _whenKey = GlobalKey();
  int? _need;
  bool _picks = false;
  Uint8List? _image;
  bool _more = false;

  static const _needs = <(String, int?)>[('Egal', null), ('1', 1), ('2', 2), ('3', 3), ('4', 4), ('5+', 6), ('10+', 10)];

  Future<void> _pickImage() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, imageQuality: 82);
    if (f == null) return;
    final b = await f.readAsBytes();
    if (b.length > 8 * 1024 * 1024) return;
    if (mounted) setState(() => _image = b);
  }

  @override
  void initState() {
    super.initState();
    _spot = widget.spot;
    _group = widget.group;
    _activity = widget.activity ?? (widget.spot == null ? null : activityForSpot(widget.spot!));
    // Gruppe vorbelegt: "Mehr" gleich offen zeigen (Spot steht jetzt eh oben).
    _more = widget.group != null;
    _note.addListener(() => setState(() {}));
    final e = widget.event;
    if (e != null) {
      _spot = context.store.spot(e.spotId) ?? _spot;
      _when = WhenValue.event(e.start);
      _note.text = 'Aktivität zu ${e.title} starten';
    }
  }

  @override
  void dispose() {
    _note.dispose();
    _scroll.dispose();
    super.dispose();
  }

  DateTime? _at() => _when.at(DateTime.now());

  bool get _hasWhat => _activity != null || _note.text.trim().isNotEmpty || _spot != null;

  /// Was noch fehlt, als Knopftext. Null = alles da.
  (String, GlobalKey)? get _missing {
    if (!_hasWhat) return ('Wähl, was ihr macht', _whatKey);
    if (_when.needsDay) return ('Wähl, wann', _whenKey);
    if (_when.needsTime) return ('Wähl eine Uhrzeit', _whenKey);
    return null;
  }

  void _jumpTo(GlobalKey k) {
    final c = k.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic, alignment: 0.1);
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
          if (spots.isEmpty) Text('Keine Spots in deiner Nähe.', style: LoclType.text),
          for (final s in spots)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const DaleIcon(DaleIcons.place),
              title: Text(s.name, style: LoclType.textStrong),
              subtitle: Text('${s.categoryLabel} · ${s.distanceText}', style: LoclType.meta),
              onTap: () => Navigator.pop(c, s),
            ),
        ]),
      ),
    );
    if (s != null && mounted) setState(() => _spot = s);
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(t, style: LoclType.textStrong.copyWith(fontSize: 16)),
      );

  /// Kurz zusammengefasst, was schon steht ("Tennis · morgen 19:00 · Ort offen").
  /// Steht unten am Knopf statt als große Karte oben (wurde beim Scrollen
  /// unter dem Kopf abgeschnitten).
  String _summary() {
    final note = _note.text.trim();
    final what = _activity ?? (note.isEmpty ? null : note);
    final at = _at();
    final when = switch (_when.kind) {
      WhenKind.open => 'Zeit offen',
      WhenKind.unset => null,
      _ when at == null => null,
      _ => whenText(at, DateTime.now().subtract(const Duration(seconds: 1))),
    };
    return [
      if (what != null) what,
      if (when != null) when,
      _spot?.name ?? _group?.name ?? 'Ort offen',
      if (_need != null) '$_need frei',
    ].join(' · ');
  }

  Widget _row(IconData icon, String title, String value, VoidCallback onTap, {VoidCallback? onClear}) => Material(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              DaleIcon(icon, size: 20, color: LoclColors.ink),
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
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const DaleIcon(DaleIcons.groups),
                title: Text(g.name, style: LoclType.textStrong),
                onTap: () => Navigator.pop(c, g)),
        ]),
      ),
    );
    if (g != null && mounted) setState(() => _group = g);
  }

  @override
  Widget build(BuildContext context) {
    final groups = context.store.myGroups;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final missing = _missing;
    final noteLen = _note.text.characters.length;
    // Mehr eingeklappt: kurz sagen, was darin steckt bzw. was gewählt ist.
    final moreHint = [
      _need == null ? 'Plätze' : '$_need frei',
      _picks ? 'Ich wähle aus' : 'Wer darf mit',
      if (_image != null) 'Foto ✓' else 'Foto',
      if (groups.isNotEmpty) _group?.name ?? 'Gruppe',
    ].join(' · ');
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Aktivität starten'),
      // Belal 15.12.: klare Reihenfolge Was → Wann → Wo, Rest unter "Mehr".
      body: ListView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          KeyedSubtree(key: _whatKey, child: _label('Was macht ihr?')),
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
                      Text(a,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: _activity == a ? LoclColors.pureWhite : LoclColors.ink)),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
              controller: _note,
              maxLength: 140,
              maxLines: 5,
              minLines: 2,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              // Zähler erst kurz vor der Grenze (war als verwaistes "0/140" zu sehen).
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => currentLength < 110
                  ? null
                  : Text('$currentLength/$maxLength', style: LoclType.meta.copyWith(fontSize: 12)),
              decoration: loclInput(noteLen == 0 ? 'Was genau? (freiwillig)' : 'Was genau?', hint: 'z. B. Endlich mal wieder Tennis, mittleres Niveau')),
          KeyedSubtree(key: _whenKey, child: _label('Wann?')),
          WhenPicker(
            value: _when,
            eventAt: widget.event?.start,
            onChanged: (v) {
              HapticFeedback.selectionClick();
              setState(() => _when = v);
            },
          ),
          _label('Wo?'),
          _row(DaleIcons.place, 'Spot', _spot?.name ?? 'Offen', _pickSpot, onClear: _spot == null ? null : () => setState(() => _spot = null)),
          const SizedBox(height: 14),
          InkWell(
            onTap: () => setState(() => _more = !_more),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: LoclColors.ink),
                const SizedBox(width: 6),
                Text('Mehr', style: LoclType.textStrong.copyWith(fontSize: 15)),
                const SizedBox(width: 8),
                if (!_more)
                  Expanded(child: Text(moreHint, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 13)))
                else
                  Text('freiwillig', style: LoclType.meta.copyWith(fontSize: 13)),
              ]),
            ),
          ),
          if (_more) ...[
            _label('Wie viele können mit?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in _needs) LoclChip(label: n.$1, height: 34, selected: _need == n.$2, onTap: () => setState(() => _need = n.$2)),
            ]),
            _label('Wer darf mit?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              LoclChip(label: 'Alle direkt', height: 34, selected: !_picks, onTap: () => setState(() => _picks = false)),
              LoclChip(label: 'Ich wähle aus', height: 34, selected: _picks, onTap: () => setState(() => _picks = true)),
            ]),
            const SizedBox(height: 12),
            if (_image == null)
              _row(Icons.add_photo_alternate_outlined, 'Foto', 'Hinzufügen', _pickImage)
            else
              Stack(children: [
                ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(_image!, height: 160, width: double.infinity, fit: BoxFit.cover)),
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: () => setState(() => _image = null),
                    child: const CircleAvatar(radius: 15, backgroundColor: Colors.black54, child: Icon(Icons.close_rounded, size: 18, color: Colors.white)),
                  ),
                ),
              ]),
            if (groups.isNotEmpty) ...[
              const SizedBox(height: 12),
              _row(DaleIcons.groups, 'Gruppe', _group?.name ?? 'Keine', () => _pickGroup(groups.take(20).toList()),
                  onClear: _group == null ? null : () => setState(() => _group = null)),
            ],
          ],
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: LoclColors.white, border: Border(top: BorderSide(color: LoclColors.line))),
        padding: EdgeInsets.fromLTRB(20, 10, 20, bottom + 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Was schon steht, in einer Zeile. Ersetzt die große Vorschau oben.
          if (_hasWhat || !_when.needsDay)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_summary(), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 13)),
            ),
          // Belal 15.12.: der Knopf sagt, was noch fehlt, und springt dorthin,
          // statt blass mit losem Hinweis darüber.
          missing != null
              ? LoclButton(label: missing.$1, expand: true, variant: LoclButtonVariant.soft, onPressed: () => _jumpTo(missing.$2))
              : LoclButton(
                  label: 'Aktivität starten',
                  expand: true,
                  onPressed: () => Navigator.pop(
                    context,
                    _Gesuch(
                        activity: _activity,
                        note: _activity == null && _note.text.trim().isEmpty ? 'Treffen bei ${_spot!.name}' : _note.text,
                        spot: _spot,
                        at: _at(),
                        group: _group,
                        spotsNeeded: _need,
                        image: _image,
                        picks: _picks),
                  ),
                ),
        ]),
      ),
    );
  }
}

/// Das "Inserat" einer Aktivität als eigene Seite (Entwurf 13.12.):
/// Bild, wer gestartet hat, Text, Symbolzeile (Zeit, Spot, Plätze), wer dabei
/// ist (mit freien Plätzen), Gruppenchat mit Schloss, unten "Bin dabei".
Future<void> showMeetup(BuildContext context, LoclMeetup m) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MeetupPage(meetup: m)));

class MeetupPage extends StatefulWidget {
  const MeetupPage({super.key, required this.meetup});
  final LoclMeetup meetup;

  @override
  State<MeetupPage> createState() => _MeetupPageState();
}

class _MeetupPageState extends State<MeetupPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final meetup = widget.meetup;
    final store = context.store;
    // Immer den aktuellen Stand (Zusagen) zeigen.
    final m = [...store.meetups, ...store.allMeetups].where((x) => x.id == meetup.id).firstOrNull ?? meetup;
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final mine = m.host.id == store.userId;
    final joined = store.joinedMeetup(m) && !mine;
    final now = store.now;
    final color = activityColor(m.activity);
    final friend = !mine && store.following.contains(m.host.id);
    final group = m.groupId == null ? null : [...store.myGroups, ...store.publicGroups].where((g) => g.id == m.groupId).firstOrNull;
    final left = m.spotsLeft;
    final where = meetupWhere(context, m);
    final badge = meetupWhen(m, now);
    final people = [m.host, ...m.joiners];
    final free = left == null ? 0 : left.clamp(0, 4);
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Column(children: [
        Expanded(
          // Belal 14.12.: gleicher Aufbau wie Orts- und Eventseite.
          child: Stack(children: [
           ListView(controller: _scroll, padding: EdgeInsets.zero, children: [
            DetailCover(
              title: meetupText(context, m),
              kicker: [if (m.activity != null) m.activity!, 'Aktivität'].join(' · '),
              image: m.imageUrl ?? (spot == null ? null : store.coverFor(spot)),
              color: color,
              height: 220,
              placeholder: Align(alignment: const Alignment(0.8, -0.1), child: Icon(activityIcon(m.activity ?? ''), size: 96, color: const Color(0x55111111))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InkWell(
                  onTap: () => LoclRoutes.person(context, m.host),
                  child: Row(children: [
                    personAvatarOf(m.host, size: 30),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: mine ? 'Du' : m.host.firstName, style: LoclType.textStrong.copyWith(fontSize: 13)),
                          if (!mine) WidgetSpan(alignment: PlaceholderAlignment.middle, child: LevelBadge(person: m.host, compact: true)),
                          TextSpan(
                              text: ' ${mine ? 'hast' : 'hat'} gestartet${friend ? ' · ihr folgt euch' : ''}', style: LoclType.text.copyWith(fontSize: 13)),
                        ]),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                // Fakten als Chips wie auf Orts- und Eventseite.
                Wrap(spacing: 8, runSpacing: 8, children: [
                  DetailChip(DaleIcons.clock, meetupWhen(m, now)),
                  DetailChip(DaleIcons.place, spot == null ? where : spot.name, onTap: spot == null ? null : () => LoclRoutes.spot(context, spot)),
                  if (spot?.distanceKm != null) DetailChip(DaleIcons.walk, reachText(spot!.distanceKm)),
                  if (left != null) DetailChip(DaleIcons.friends, left == 0 ? 'voll' : m.picks ? 'sucht $left' : '$left frei'),
                  if (m.picks) const DetailChip(DaleIcons.check, 'Auf Anfrage'),
                ]),
                DetailHeading('Dabei', icon: DaleIcons.friends, note: '${people.length}${m.spotsNeeded != null ? ' von ${m.spotsNeeded! + 1}' : ''}', top: 22),
                DetailPeople(people: people, following: store.following, meId: store.userId, free: free),
                if (group != null || m.interested.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                      [
                        if (group != null) '${store.isMember(group.id) ? 'Aus deiner Gruppe' : 'Aus der Gruppe'} ${group.name}',
                        if (m.interested.isNotEmpty) '${m.interested.length} interessiert',
                      ].join(' · '),
                      style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.grey)),
                ],
                // "Ich wähle aus": Anfragen annehmen oder ablehnen (nur Ersteller).
                if (mine && m.picks) ...[
                  DetailHeading(m.requested.isEmpty ? 'Noch keine Anfragen' : 'Anfragen', icon: DaleIcons.bell, top: 22),
                  if (m.requested.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Du entscheidest, wer mitkommt.', style: LoclType.meta),
                    ),
                  for (final p in m.requested)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => LoclRoutes.person(context, p),
                      leading: personAvatarOf(p, size: 40),
                      title: Text(p.firstName, style: LoclType.textStrong),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        TextButton(
                            onPressed: () => _decideRequest(context, m, p, false),
                            child: Text('Ablehnen', style: LoclType.textStrong.copyWith(color: LoclColors.grey, fontSize: 14))),
                        const SizedBox(width: 4),
                        LoclButton(label: 'Annehmen', onPressed: m.isFull ? null : () => _decideRequest(context, m, p, true)),
                      ]),
                    ),
                ],
                const SizedBox(height: 16),
                // K9: Chat-Knopf mit Schloss, geht nach "Bin dabei" auf.
                Material(
                  // Theme-Farbe: im Dunkelmodus war die Zeile weiß mit weißer Schrift (Simulator-Test 14.12.).
                  color: LoclColors.cream,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: mine || joined ? () => MeetupChatScreen.open(context, m) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(children: [
                        DaleIcon(DaleIcons.chat, size: 20, color: mine || joined ? LoclColors.ink : LoclColors.grey),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('Gruppenchat',
                              style: LoclType.textStrong.copyWith(fontSize: 14, color: mine || joined ? LoclColors.ink : LoclColors.grey)),
                        ),
                        mine || joined
                            ? Icon(Icons.chevron_right_rounded, color: LoclColors.grey)
                            : Icon(Icons.lock_outline_rounded, size: 18, color: LoclColors.grey),
                      ]),
                    ),
                  ),
                ),
                if (joined && _arrivalWindow(m, now)) ...[
                  const SizedBox(height: 10),
                  LoclButton(
                    label: _arrived.contains(m.id) ? 'Bin da ✓' : 'Ich bin da',
                    icon: Icons.where_to_vote_outlined,
                    variant: _arrived.contains(m.id) ? LoclButtonVariant.success : LoclButtonVariant.soft,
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
                ],
                const SizedBox(height: 6),
                Row(children: [
                  Tooltip(
                    triggerMode: TooltipTriggerMode.tap,
                    showDuration: const Duration(seconds: 6),
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: LoclColors.ink, borderRadius: BorderRadius.circular(14)),
                    textStyle: LoclType.meta.copyWith(color: LoclColors.white, fontSize: 13),
                    message: 'Triff dich nur an öffentlichen Orten, sag jemandem Bescheid, wo du bist, und geh, wenn sich etwas falsch anfühlt.',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      // K8: nur das Schild, der Text kommt beim Tippen.
                      child: Semantics(label: 'Sicher treffen', child: Icon(Icons.shield_outlined, size: 20, color: LoclColors.grey)),
                    ),
                  ),
                  const Spacer(),
                  if (!mine)
                    TextButton.icon(
                      onPressed: () async {
                        if (!await ensureSignedIn(context)) return;
                        if (context.mounted) LoclRoutes.dm(context, m.host);
                      },
                      icon: DaleIcon(DaleIcons.chat, size: 18, color: LoclColors.grey),
                      label: Text('Nachricht', style: LoclType.meta.copyWith(fontSize: 13)),
                    ),
                  if (!mine)
                    TextButton.icon(
                      onPressed: () => reportContent(context, type: 'meetup', id: m.id, what: 'Aktivität'),
                      icon: Icon(Icons.flag_outlined, size: 18, color: LoclColors.grey),
                      label: Text('Melden', style: LoclType.meta.copyWith(fontSize: 13)),
                    ),
                ]),
              ]),
            ),
          ]),
           DetailTopBar(controller: _scroll, actions: [
             Container(
               padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
               decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(12)),
               child: Text(badge, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
             ),
           ]),
          ]),
        ),
        // Unten fest: Bin dabei (2/3) + Freunde fragen (1/3).
        Container(
          decoration: BoxDecoration(color: LoclColors.white, border: Border(top: BorderSide(color: LoclColors.line))),
          padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
          child: Row(children: [
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: mine
                      ? () => shareMeetup(context, m)
                      : (!joined && m.isFull)
                          ? null
                          : () => _toggleJoin(context, m, joined),
                  style: FilledButton.styleFrom(
                    backgroundColor: mine || joined ? const Color(0xFF111111) : LoclColors.pink,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(
                        mine
                            ? Icons.ios_share_rounded
                            : joined
                                ? Icons.check_rounded
                                : m.isFull
                                    ? Icons.block_rounded
                                    : Icons.add_rounded,
                        size: 20,
                        color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                        mine
                            ? 'Teilen'
                            : !joined && m.isFull
                                ? 'Voll'
                                : joinLabel(context, m, joined),
                        style: LoclType.textStrong.copyWith(fontSize: 15, color: Colors.white)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: () => spot != null ? inviteFriends(context, spot, what: m.activity ?? 'Aktivität', at: m.startsAt) : shareMeetup(context, m),
                  // "Freunde fragen" passte im Drittel nicht ("Freunde …", Simulator-Test 14.12.).
                  style: FilledButton.styleFrom(
                    backgroundColor: LoclColors.cream,
                    foregroundColor: LoclColors.ink,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    DaleIcon(DaleIcons.invite, size: 18, color: LoclColors.ink),
                    const SizedBox(width: 6),
                    Flexible(
                        child: Text('Einladen',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.ink))),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Symbol je Aktivität (Raster beim Starten).
IconData activityIcon(String a) => switch (a) {
      'Tennis' || 'Padel' => DaleIcons.sport,
      'Laufen' => Icons.directions_run_rounded,
      'Fitness' => Icons.fitness_center_rounded,
      'Bouldern' => Icons.terrain_rounded,
      'Fußball' => Icons.sports_soccer_rounded,
      'Tanzen' => DaleIcons.nightlife,
      'Yoga' => Icons.self_improvement_rounded,
      'Brettspiele' => Icons.casino_rounded,
      'Ausgehen' => DaleIcons.bar,
      'Kaffee' => DaleIcons.cafe,
      _ => DaleIcons.foryou,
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
Future<void> shareMeetup(BuildContext context, LoclMeetup m) => shareMeetupCard(context, m);

/// Zeit und Ort als kleine Symbol-Zeile: (Uhr) Sa 10:00  (Pin) Vits Kaffee.
Widget _metaIcons(BuildContext context, LoclMeetup m, bool showSpot, Color c) {
  final store = context.store;
  final where = meetupWhere(context, m);
  final style = LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: c);
  final hasPlace = showSpot && where != 'Ort offen';
  final spot = m.spotId == null ? null : store.spot(m.spotId!);
  final walk = spot?.distanceKm == null ? null : walkText(spot!.distanceKm).replaceAll(' zu Fuß', '');
  final left = m.spotsLeft;
  // K2: eine Symbolzeile "Uhr 19:00 · Pin Spot 8 Min. · Leute 2 frei".
  return Row(children: [
    DaleIcon(DaleIcons.clock, size: 13, color: c),
    const SizedBox(width: 3),
    Text(m.startsAt == null ? 'offen' : meetupWhen(m, store.now), style: style),
    if (hasPlace) ...[
      const SizedBox(width: 8),
      DaleIcon(DaleIcons.place, size: 13, color: c),
      const SizedBox(width: 2),
      Flexible(child: Text(walk == null ? where : '$where · $walk', maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
    ],
    if (left != null) ...[
      const SizedBox(width: 8),
      DaleIcon(DaleIcons.friends, size: 13, color: c),
      const SizedBox(width: 2),
      Text(left == 0 ? 'voll' : '$left frei', style: style),
    ],
  ]);
}

/// Bildfläche der Aktivitätskarte (Entwurf): Foto oder großes Symbol,
/// oben links wer startet, oben rechts wann (schwarz, Großbuchstaben).
class _ActHero extends StatelessWidget {
  const _ActHero({required this.m, required this.mine});
  final LoclMeetup m;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final base = activityColor(m.activity);
    final deep = Color.lerp(base, const Color(0xFF111111), 0.55)!;
    final friend = store.following.contains(m.host.id);
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final img = m.imageUrl ?? (spot == null ? null : store.coverFor(spot));
    if (img == null && spot != null) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers([spot]));
    final who = mine
        ? 'Du'
        : friend
            ? '${m.host.firstName} · befreundet'
            : m.host.firstName;
    final when = meetupWhen(m, now); // K25/K26: ein Format, keine Großbuchstaben
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: textScaled(context, 132),
        child: Stack(fit: StackFit.expand, children: [
          Container(
            color: Color.lerp(base, Colors.white, 0.25),
            alignment: Alignment.center,
            child: Icon(activityIcon(m.activity ?? ''), size: 64, color: deep),
          ),
          // Platzhalter-Bild (Belal 13.12.): eigenes Foto, sonst das Foto des Orts.
          if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
          if (img != null)
            const DecoratedBox(
                decoration:
                    BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.center, colors: [Color(0x40000000), Color(0x00000000)]))),
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              decoration: BoxDecoration(color: LoclColors.chip, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                personAvatarOf(m.host, size: 24),
                const SizedBox(width: 6),
                Text(who, style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111))),
              ]),
            ),
          ),
          Positioned(
            right: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(10)),
              child: Text(when, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.3)),
            ),
          ),
        ]),
      ),
    );
  }
}
