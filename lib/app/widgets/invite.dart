import '../data/share_track.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'auth_gate.dart';
import 'cards.dart';
import 'chat_share.dart';
import 'common.dart';
import 'invite_contacts.dart';

/// Einladung zu einem Spot steckt als unsichtbare Markierung am Ende einer
/// Direktnachricht: "Text\n⟦spot:<id>|<ISO-Zeit oder leer>⟧".
final _marker = RegExp(r'\n?⟦spot:([^|⟧]+)\|([^⟧]*)⟧');

/// (Text ohne Markierung, Spot-ID, Uhrzeit)
(String, String?, DateTime?) parseInvite(String body) {
  final m = _marker.firstMatch(body);
  if (m == null) return (body, null, null);
  return (body.replaceFirst(_marker, '').trim(), m.group(1), DateTime.tryParse(m.group(2) ?? '')?.toLocal());
}

/// Zeit-Feld "tipp": Spot nur geteilt, keine Einladung mit Uhrzeit.
const _shareTag = 'tipp';

/// Markierung für eine Spot-Nachricht: Einladung (mit Zeit) oder Spot-Tipp.
String spotMarker(String spotId, {DateTime? at, bool share = false}) =>
    '\n⟦spot:$spotId|${share ? _shareTag : at?.toUtc().toIso8601String() ?? ''}⟧';

bool isSpotShare(String body) => _marker.firstMatch(body)?.group(2) == _shareTag;

/// Nachrichtentext ohne Einladungs-Markierung (für Vorschauen).
String plainMessage(String body) {
  final item = plainItem(body);
  if (item != null) return item;
  final (t, id, _) = parseInvite(body);
  if (id == null) return body;
  final label = isSpotShare(body) ? '📍 Spot geteilt' : '📍 Einladung';
  return '$label${t.isEmpty ? '' : ': $t'}';
}

String _when(DateTime? t, DateTime now) {
  if (t == null) return 'Zeit offen';
  final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  final d = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (d == 0) return t.isBefore(now.add(const Duration(minutes: 20))) ? 'Jetzt' : 'Heute $hm';
  if (d == 1) return 'Morgen $hm';
  return '${const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][t.weekday - 1]} $hm';
}

/// Einladungskarte in der Chat-Blase.
class InviteBubble extends StatelessWidget {
  const InviteBubble({super.key, required this.body, required this.mine, required this.sender});
  final String body;
  final bool mine;
  final LoclPerson sender;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final (text, spotId, at) = parseInvite(body);
    final share = isSpotShare(body);
    final spot = spotId == null ? null : store.spot(spotId);
    if (spot == null && spotId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => store.fetchSpots([spotId]));
    }
    final cover = spot == null ? null : store.coverFor(spot);
    final fg = LoclColors.ink;
    return SizedBox(
      width: 230,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(share ? '📍 SPOT-TIPP' : '📍 EINLADUNG', style: LoclType.meta.copyWith(fontSize: 10.5, fontWeight: FontWeight.w800, color: LoclColors.pink)),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: spot == null ? null : () => LoclRoutes.spot(context, spot),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                height: 110, width: double.infinity,
                child: cover != null
                    ? NetImage(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SpotFallback(spot))
                    : SpotFallback(spot),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(spot?.name ?? 'Spot', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
                  Text([
                    if (!share) _when(at, store.now),
                    if (share && spot != null) spot.categoryLabel,
                    if (spot != null && spot.distanceText.isNotEmpty) spot.distanceText,
                  ].join(' · '),
                      style: LoclType.meta.copyWith(fontWeight: FontWeight.w700, color: LoclColors.pink)),
                ]),
              ),
            ]),
          ),
        ),
        if (text.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(text, style: LoclType.text.copyWith(color: fg, fontSize: 15)),
        ],
        if (!mine && !share) ...[
          const SizedBox(height: 8),
          Row(children: [
            _Quick(label: 'Bin dabei', onTap: () => _reply(context, 'Bin dabei!')),
            const SizedBox(width: 6),
            _Quick(label: 'Heute nicht', onTap: () => _reply(context, 'Heute klappt es leider nicht.')),
          ]),
        ],
      ]),
    );
  }

  Future<void> _reply(BuildContext context, String text) async {
    try {
      await context.store.api.sendDm(sender.id, text);
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (context.mounted) showLoclSnack(context, errorText(e));
    }
  }
}

class _Quick extends StatelessWidget {
  const _Quick({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: LoclColors.line)),
          child: Text(label, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
        ),
      );
}

/// "Mit Freunden hingehen": Spot als Einladung (Zeit + kurzer Text) an
/// eine oder mehrere Personen schicken, denen man folgt.
/// Mit [what] und [at] lädt man zu einem Event oder einer Aktivität ein
/// (feste Zeit, keine Zeit-Auswahl).
Future<void> inviteFriends(BuildContext context, LoclSpot spot, {String? what, DateTime? at}) async {
  if (!await ensureSignedIn(context)) return;
  if (!context.mounted) return;
  // Belal 15.12.: Blatt geht gleich in voller Höhe auf, damit nichts springt
  // (Pillen, Tastatur). Die Liste füllt den freien Platz.
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: LoclColors.white,
    builder: (_) => _InviteSheet(spot: spot, what: what, at: at),
  );
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet({required this.spot, this.what, this.at});
  final LoclSpot spot;
  final String? what;
  final DateTime? at;
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  final _text = TextEditingController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _textFocus = FocusNode();
  List<LoclPerson>? _people;
  final _picked = <String>{};
  final _pickedGroups = <String>{};
  String _when = 'Jetzt';
  bool _busy = false;

  static const _whens = inviteWhens;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _searchFocus.addListener(() => setState(() {}));
    _textFocus.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _load(); });
  }

  /// Freunde laden; wem ich zuletzt geschrieben habe, steht vorne.
  Future<void> _load() async {
    final api = context.store.api;
    try {
      final res = await Future.wait([api.followingPeople(), api.inbox().catchError((_) => <Conversation>[])]);
      final people = res[0] as List<LoclPerson>;
      final recent = [for (final c in res[1] as List<Conversation>) c.partner.id];
      int rank(LoclPerson p) {
        final i = recent.indexOf(p.id);
        return i < 0 ? 1 << 20 : i;
      }
      people.sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      if (mounted) setState(() => _people = people);
    } catch (_) {
      if (mounted) setState(() => _people = []);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  DateTime? _at() => widget.at ?? inviteTime(_when);

  int get _count => _picked.length + _pickedGroups.length;

  void _closeKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _send() async {
    if (_count == 0) return;
    _closeKeyboard();
    setState(() => _busy = true);
    final at = _at();
    final typed = _text.text.trim();
    final text = typed.isEmpty && widget.what != null ? 'Kommst du mit zu ${widget.what}?' : typed;
    final body = '$text${spotMarker(widget.spot.id, at: at)}';
    final api = context.store.api;
    try {
      for (final id in _picked) {
        await api.sendDm(id, body);
      }
      // Eine Gruppe bekommt die Einladung einmal in ihren Chat.
      for (final id in _pickedGroups) {
        await api.sendGroupMessage(id, body);
      }
      if (!mounted) return;
      Navigator.pop(context);
      showLoclSnack(context, _count == 1 ? 'Einladung geschickt.' : '$_count Einladungen geschickt.');
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
      }
    }
  }

  void _toggle(String id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
  void _toggleGroup(String id) => setState(() => _pickedGroups.contains(id) ? _pickedGroups.remove(id) : _pickedGroups.add(id));

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final people = _people;
    final q = _search.text.trim().toLowerCase();
    final groups = store.myGroups.where((g) => q.isEmpty || g.name.toLowerCase().contains(q)).toList();
    final shown = (people ?? const <LoclPerson>[])
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q) || (p.username?.toLowerCase().contains(q) ?? false))
        .toList();
    final pickedPeople = (people ?? const <LoclPerson>[]).where((p) => _picked.contains(p.id)).toList();
    final pickedGroups = store.myGroups.where((g) => _pickedGroups.contains(g.id)).toList();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final searching = _searchFocus.hasFocus;
    final writing = _textFocus.hasFocus;
    final hasList = people != null && !(people.isEmpty && store.myGroups.isEmpty);

    // Aufbau (Belal 15.12.): Kopf, Suche und Auswahl oben fest, die Liste
    // füllt die Mitte, Wann/Nachricht/Knopf unten fest. Bei offener Tastatur
    // bleibt der Knopf direkt darüber sichtbar; Wischen in der Liste, Tippen
    // daneben oder "Fertig" schließen die Tastatur.
    return SizedBox(
      height: MediaQuery.sizeOf(context).height,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _closeKeyboard,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, keyboard > 0 ? keyboard + 10 : 0),
          child: SafeArea(
            top: false,
            bottom: keyboard == 0,
            minimum: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Connections fragen', style: LoclType.heading),
                    Text('Schick ${widget.what ?? widget.spot.name} als Einladung.', style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                IconButton(
                  tooltip: 'Schließen',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                  visualDensity: VisualDensity.compact,
                ),
              ]),
              if (!writing) ...[
                const SizedBox(height: 12),
                if (people == null)
                  const Expanded(child: SingleChildScrollView(physics: NeverScrollableScrollPhysics(), child: SkeletonList(count: 4)))
                else if (!hasList)
                  Expanded(child: Text('Du folgst noch niemandem. Finde Freunde über dein Profil.', style: LoclType.meta))
                else ...[
                  TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    inputFormatters: [LengthLimitingTextInputFormatter(40)],
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _closeKeyboard(),
                    decoration: loclInput('Wen? Name oder Gruppe suchen').copyWith(
                      counterText: '',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: searching || q.isNotEmpty
                          ? IconButton(
                              tooltip: 'Suche schließen',
                              icon: const Icon(Icons.close_rounded, size: 20),
                              onPressed: () {
                                _search.clear();
                                _closeKeyboard();
                              },
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                  // Feste Höhe für die Auswahl, damit die Liste beim Antippen nicht springt.
                  SizedBox(
                    height: 46,
                    child: pickedPeople.isEmpty && pickedGroups.isEmpty
                        ? Align(alignment: Alignment.centerLeft, child: Text('Tipp an, wen du fragen willst.', style: LoclType.meta))
                        : Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: ListView(scrollDirection: Axis.horizontal, children: [
                              for (final g in pickedGroups) _Picked(label: g.name, icon: DaleIcons.groups, onRemove: () => _toggleGroup(g.id)),
                              for (final p in pickedPeople) _Picked(label: p.firstName, person: p, onRemove: () => _toggle(p.id)),
                            ]),
                          ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      children: [
                        if (groups.isNotEmpty) ...[
                          Padding(padding: const EdgeInsets.only(top: 4, bottom: 4), child: Text('Gruppen', style: LoclType.meta)),
                          for (final g in groups)
                            _PickRow(
                              leading: CircleAvatar(radius: 18, backgroundColor: LoclColors.lilac, child: DaleIcon(DaleIcons.groups, size: 18, color: LoclColors.ink)),
                              title: g.name,
                              subtitle: 'Ganze Gruppe',
                              selected: _pickedGroups.contains(g.id),
                              onTap: () => _toggleGroup(g.id),
                            ),
                        ],
                        if (shown.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 4),
                            child: Text(q.isEmpty ? 'Connections · zuletzt geschrieben zuerst' : 'Connections', style: LoclType.meta),
                          ),
                        for (final p in shown)
                          _PickRow(
                            leading: personAvatarOf(p, size: 36),
                            title: p.name,
                            subtitle: p.username == null ? null : p.handle,
                            selected: _picked.contains(p.id),
                            onTap: () => _toggle(p.id),
                          ),
                        if (shown.isEmpty && groups.isEmpty)
                          Padding(padding: const EdgeInsets.all(12), child: Text('Niemand gefunden.', style: LoclType.meta)),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ],
              ] else
                const Spacer(),
              // Unten fest. Beim Suchen nur der Knopf, damit die Liste Platz hat.
              const Divider(height: 1),
              if (!searching) ...[
                if (widget.at == null) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final w in _whens)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: LoclChip(label: w, height: 34, selected: _when == w, onTap: () => setState(() => _when = w)),
                        ),
                    ]),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _text, focusNode: _textFocus,
                  maxLength: 140, minLines: writing ? 3 : 1, maxLines: writing ? 5 : 2,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _closeKeyboard(),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: loclInput('Nachricht (optional)', hint: 'z. B. Lust auf ein Bier? Ich bin um 7 da.').copyWith(
                    counterText: writing ? null : '',
                    suffixIcon: writing
                        ? IconButton(tooltip: 'Fertig', icon: const Icon(Icons.keyboard_hide_rounded, size: 20), onPressed: _closeKeyboard)
                        : null,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              LoclButton(
                label: _count == 0 ? 'Wähl jemanden aus' : (_count == 1 ? 'Einladung schicken' : '$_count Einladungen schicken'),
                expand: true,
                onPressed: _busy || _count == 0 ? null : _send,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({required this.leading, required this.title, this.subtitle, required this.selected, required this.onTap});
  final Widget leading;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
                if (subtitle != null) Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12)),
              ]),
            ),
            Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: selected ? LoclColors.pink : LoclColors.line),
          ]),
        ),
      );
}

class _Picked extends StatelessWidget {
  const _Picked({required this.label, this.person, this.icon, required this.onRemove});
  final String label;
  final LoclPerson? person;
  final IconData? icon;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
          decoration: BoxDecoration(color: LoclColors.blush, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (person != null) personAvatarOf(person!, size: 24) else DaleIcon(icon, size: 18, color: LoclColors.pink),
            const SizedBox(width: 6),
            Text(label, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
            GestureDetector(onTap: onRemove, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 14))),
          ]),
        ),
      );
}

const inviteWhens = ['Jetzt', 'In 1 Std', 'Heute Abend', 'Morgen', 'Offen'];

DateTime? inviteTime(String when) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return switch (when) {
    'Jetzt' => now,
    'In 1 Std' => now.add(const Duration(hours: 1)),
    'Heute Abend' => now.hour >= 19 ? now.add(const Duration(minutes: 30)) : today.add(const Duration(hours: 19)),
    'Morgen' => today.add(const Duration(days: 1, hours: 18)),
    _ => null,
  };
}

/// Spot im Chat teilen oder als Aktivität vorschlagen: oben der Spot, an dem
/// ich gerade bin, darunter Suche und Spots in der Nähe.
/// Ergebnis: (Spot, Uhrzeit bei Vorschlag, Begleittext).
Future<(LoclSpot, DateTime?, String)?> pickSpotForChat(BuildContext context, {required bool withTime}) =>
    showModalBottomSheet<(LoclSpot, DateTime?, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (_) => _SpotPickSheet(withTime: withTime),
    );

class _SpotPickSheet extends StatefulWidget {
  const _SpotPickSheet({required this.withTime});
  final bool withTime;
  @override
  State<_SpotPickSheet> createState() => _SpotPickSheetState();
}

class _SpotPickSheetState extends State<_SpotPickSheet> {
  final _search = TextEditingController();
  final _note = TextEditingController();
  List<LoclSpot> _here = [];
  List<LoclSpot>? _results;
  LoclSpot? _picked;
  String _when = 'Heute Abend';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final here = await context.store.spotsHere();
        if (mounted) setState(() => _here = here.take(3).toList());
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _note.dispose();
    super.dispose();
  }

  void _query(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() => _results = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await context.store.search(q.trim());
        if (mounted) setState(() => _results = r);
      } catch (_) {
        if (mounted) setState(() => _results = []);
      }
    });
  }

  void _choose(LoclSpot s) {
    if (!widget.withTime) {
      Navigator.pop(context, (s, null, ''));
      return;
    }
    setState(() => _picked = s);
  }

  Widget _row(LoclSpot s, {bool here = false}) {
    final store = context.store;
    final cover = store.coverFor(s);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => _choose(s),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 46, height: 46,
          child: cover != null
              ? NetImage(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SpotFallback(s))
              : SpotFallback(s),
        ),
      ),
      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
      subtitle: Text(
          [if (here) 'Du bist gerade hier', s.categoryLabel, if (!here && s.distanceText.isNotEmpty) s.distanceText].join(' · '),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: LoclType.meta.copyWith(color: here ? LoclColors.pink : LoclColors.grey)),
      trailing: _picked?.id == s.id ? const Icon(Icons.check_circle_rounded, color: LoclColors.pink) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final list = _results ?? store.nearby.where((s) => s.hasName).take(20).toList();
    final h = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SizedBox(
          height: h * 0.72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(widget.withTime ? 'Aktivität vorschlagen' : 'Spot teilen', style: LoclType.pageTitle),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                onChanged: _query,
                textInputAction: TextInputAction.search,
                decoration: loclInput('Spot suchen', hint: 'Name oder Kategorie').copyWith(prefixIcon: const Icon(Icons.search_rounded)),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView(children: [
                  if (_results == null)
                    for (final s in _here) _row(s, here: true),
                  if (_results == null && list.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 2),
                      child: Text('In der Nähe', style: LoclType.meta),
                    ),
                  for (final s in list) _row(s),
                  if (_results != null && _results!.isEmpty)
                    const EmptyCenter('Nichts gefunden', icon: Icons.search_off_rounded),
                ]),
              ),
              if (widget.withTime && _picked != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final w in inviteWhens)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: LoclChip(label: w, height: 34, selected: _when == w, onTap: () => setState(() => _when = w)),
                      ),
                  ]),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _note,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 140,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: loclInput('Nachricht', hint: 'Lust auf …?'),
                ),
                LoclButton(
                  label: '${_picked!.name} vorschlagen',
                  onPressed: () => Navigator.pop(context, (_picked!, inviteTime(_when), _note.text.trim())),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}


/// Freunde zu dale einladen (Onboarding + Freunde-Seite, Belal 13.12.:
/// ohne Freunde kommt man nicht wieder).
Future<void> inviteToDale(BuildContext context) => inviteFromContacts(context, fallback: () => shareDaleLink(context));

/// Einladung als Link teilen (WhatsApp & Co.). Der Link trägt den
/// Einladungs-Code, damit ihr nach der Anmeldung direkt Freunde werdet.
Future<void> shareDaleLink(BuildContext context) async {
  final store = context.store;
  final u = store.me?.username;
  final code = await store.api.myInviteCode();
  final link = (u != null && u.isNotEmpty)
      ? '${AppConfig.legalBaseUrl}/@$u${code != null ? '?i=$code' : ''}'
      : 'https://apps.apple.com/app/id6845815702';
  await SharePlus.instance.shareAs('invite', ShareParams(
    text: 'Ich bin jetzt bei dale. Da finden wir, was um uns herum los ist, und erleben es dann zusammen. Kommst du dazu? $link',
    subject: 'Komm zu dale',
  ));
}
