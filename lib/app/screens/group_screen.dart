import '../data/share_track.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../data/interests.dart';
import '../widgets/home_parts.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/avatar_stack.dart';
import '../widgets/chat_backdrop.dart';
import '../widgets/invite.dart' show plainMessage;
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/detail_parts.dart';
import '../widgets/list_media.dart';
import '../widgets/meetup_card.dart';
import '../widgets/report_sheet.dart';

/// Themen, die Admins ihrer Gruppe geben können (gleich wie die Filter).
const groupCategories = ['Sport', 'Essen & Trinken', 'Ausgehen', 'Kultur', 'Draußen', 'Spiele'];

/// Eine Gruppe: Cover mit Mitgliedern, Aktivitäten, Orte und der Chat als
/// Live-Fenster. Ohne Mitgliedschaft ist der Chat nur angedeutet.
class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key, required this.group});
  final LoclGroup group;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  late LoclGroup _group = widget.group;
  List<LoclEvent> _events = [];
  List<(LoclSpot, int)> _places = [];
  List<LoclPerson> _members = [];
  Set<String> _hosts = {};
  bool _loading = true;
  /// Letzte Nachricht im Gruppen-Chat (nur Mitglieder, letzte 6 Std.).
  ChatMessage? _lastMsg;
  final _scroll = ScrollController();
  bool _collapsed = false;

  static const _coverH = 300.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final c = _scroll.offset > _coverH - MediaQuery.paddingOf(context).top - 90;
      if (c != _collapsed) setState(() => _collapsed = c);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _isHost => _hosts.contains(context.store.userId) || _group.ownerId == context.store.userId;
  bool get _isOwner => _group.ownerId == context.store.userId;

  Future<void> _load() async {
    final store = context.store;
    try {
      // Build 72: unabhängige Abfragen parallel statt nacheinander (kürzer im Ladezustand).
      final r = await Future.wait<Object?>([
        store.api.group(_group.id),
        store.api.eventsForGroup(_group.id),
        store.api.groupMembers(_group.id).catchError((_) => <LoclPerson>[]),
        store.api.groupHosts(_group.id).catchError((_) => <String>{}),
        // "Ihre Orte": wo Mitglieder oft sind, plus Spots ihrer Aktivitäten.
        store.api.groupSpots(_group.id).catchError((_) => <(String, int)>[]),
        // Belal 19.12.: Gruppen-Chat ist zurück, Vorschau der letzten Nachricht.
        store.isMember(_group.id)
            ? store.api.lastChatMessages('group', [_group.id]).catchError((_) => <String, ChatMessage>{})
            : Future.value(<String, ChatMessage>{}),
      ]);
      final g = r[0] as LoclGroup?;
      final ev = r[1] as List<LoclEvent>;
      final members = r[2] as List<LoclPerson>;
      final hosts = r[3] as Set<String>;
      final gs = r[4] as List<(String, int)>;
      final last = (r[5] as Map<String, ChatMessage>)[_group.id];
      final ids = [for (final e in ev) e.spotId, for (final r in gs) r.$1, for (final m in store.meetupsForGroup(_group)) if (m.spotId != null) m.spotId!];
      await store.fetchSpots(ids.toSet().toList());
      await store.ensureInfo([for (final e in ev) if (store.spot(e.spotId) != null) store.spot(e.spotId)!]);
      final places = <(LoclSpot, int)>[];
      for (final r in gs) {
        if (store.spot(r.$1) case final sp?) places.add((sp, r.$2));
      }
      for (final m in store.meetupsForGroup(_group)) {
        final sp = m.spotId == null ? null : store.spot(m.spotId!);
        if (sp != null && !places.any((p) => p.$1.id == sp.id)) places.add((sp, 0));
      }
      await store.ensureInfo(places.map((p) => p.$1).toList());
      unawaited(store.ensureCovers(places.map((p) => p.$1).toList()).then((_) {
        if (mounted) setState(() {});
      }));
      if (!mounted) return;
      // Freunde zuerst im Mitglieder-Stapel.
      members.sort((a, b) => (store.isFollowing(b.id) ? 1 : 0) - (store.isFollowing(a.id) ? 1 : 0));
      setState(() {
        if (g != null) _group = g;
        _events = ev;
        _places = places.where((p) => p.$1.hasName).toList();
        _members = members;
        _hosts = hosts;
        _lastMsg = last;
      });
    } catch (_) {
      // Offline: zeigen, was wir haben.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _join() async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    try {
      await context.store.toggleMember(_group);
    } catch (_) {
      if (mounted) {
        showLoclSnack(context, _group.womenOnly
            ? 'Diese Gruppe ist nur für Frauen. Du kannst dein Geschlecht privat unter Einstellungen › Privatsphäre angeben.'
            : 'Das hat nicht geklappt. Versuch es gleich nochmal.');
      }
    }
    await _load();
  }

  Future<void> _leave() async {
    final ok = await _confirm('Gruppe verlassen?', 'Du siehst den Chat dann nicht mehr.', 'Verlassen');
    if (!ok || !mounted) return;
    await context.store.toggleMember(_group);
    await _load();
  }

  Future<bool> _confirm(String title, String text, String action) =>
      showGlassConfirm(context, title: title, text: text, action: action);

  void _share() => SharePlus.instance.shareAs('group', ShareParams(
      text: 'Komm in die Gruppe „${_group.name}“ auf dale${_group.about != null ? ': ${_group.about}' : ''}'));

  // ------------------------------------------------------------ Verwaltung
  Future<void> _menu(BuildContext anchor) async {
    final member = context.store.isMember(_group.id);
    final pick = await showGlassMenu<String>(anchor, [
      GlassMenuItem('share', Icons.ios_share_rounded, 'Einladen und teilen'),
      if (_isHost) GlassMenuItem('edit', Icons.edit_outlined, 'Gruppe bearbeiten'),
      if (_isHost) GlassMenuItem('members', Icons.manage_accounts_outlined, 'Mitglieder verwalten'),
      if (member && !_isOwner) GlassMenuItem('leave', Icons.logout_rounded, 'Gruppe verlassen', destructive: true),
      if (!_isHost) GlassMenuItem('report', Icons.flag_outlined, 'Gruppe melden', destructive: true),
      if (_isOwner) GlassMenuItem('delete', Icons.delete_outline_rounded, 'Gruppe löschen', destructive: true),
    ]);
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'share':
        _share();
      case 'edit':
        await _edit();
      case 'members':
        await _manageMembers();
      case 'leave':
        await _leave();
      case 'report':
        await reportContent(context, type: 'group', id: _group.id, what: 'Gruppe');
      case 'delete':
        if (await _confirm('Gruppe löschen?', '„${_group.name}“ mit Chat und Mitgliedern wird für alle gelöscht.', 'Löschen') && mounted) {
          try {
            await context.store.api.deleteGroup(_group.id);
            if (!mounted) return;
            unawaited(context.store.refreshGroups());
            Navigator.pop(context);
          } catch (_) {
            if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
          }
        }
    }
  }

  Future<void> _edit() async {
    final name = TextEditingController(text: _group.name);
    final about = TextEditingController(text: _group.about ?? '');
    String? category = _group.category;
    var womenOnly = _group.womenOnly;
    String? cover;
    final ok = await showGlassSheet<bool>(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Gruppe bearbeiten', style: LoclType.pageTitle),
            const SizedBox(height: 14),
            TextField(controller: name, maxLength: 60, textCapitalization: TextCapitalization.sentences, decoration: loclInput('Name')),
            const SizedBox(height: 8),
            TextField(
              controller: about,
              maxLength: 280,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: loclInput('Beschreibung'),
            ),
            const SizedBox(height: 4),
            Text('Thema', style: LoclType.meta),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in groupCategories)
                LoclChip(label: t, height: 34, selected: category == t, onTap: () => set(() => category = category == t ? null : t)),
            ]),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: womenOnly,
              onChanged: (v) => set(() => womenOnly = v),
              title: Text('Nur für Frauen', style: LoclType.menu),
              subtitle: Text('Beitreten können nur Mitglieder, die in ihren Einstellungen „Frau“ angegeben haben.', style: LoclType.meta),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add_photo_alternate_outlined),
              title: Text(cover != null ? 'Titelbild ausgewählt ✓' : 'Titelbild ändern', style: LoclType.menu),
              onTap: () async {
                final r = await pickAndUploadListMedia(c, allowVideo: false);
                if (r != null) set(() => cover = r.$1);
              },
            ),
            const SizedBox(height: 6),
            LoclButton(label: 'Speichern', onPressed: () => Navigator.pop(c, true)),
          ]),
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && mounted) {
      final api = context.store.api;
      try {
        await api.updateGroup(_group.id, name: name.text.trim(), about: about.text, coverUrl: cover);
        if (category != _group.category && category != null) {
          await api.updateGroup(_group.id, category: category).catchError((_) {});
        }
        if (womenOnly != _group.womenOnly) {
          await api.updateGroup(_group.id, womenOnly: womenOnly);
        }
        await _load();
        if (mounted) unawaited(context.store.refreshGroups());
      } catch (_) {
        if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
      }
    }
    name.dispose();
    about.dispose();
  }

  /// 15.12.: Mitglieder seitenweise (je 50) statt fest 200.
  bool _membersBusy = false;
  bool _membersEnd = false;
  bool get _membersMore => !_membersEnd && _members.isNotEmpty && _members.length < _group.memberCount;

  void _moreMembers(void Function(void Function()) set) {
    if (_membersBusy || !_membersMore) return;
    _membersBusy = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final page = await context.store.api.groupMembers(_group.id, offset: _members.length);
        if (!mounted) return;
        if (page.length < 50) _membersEnd = true;
        final have = {for (final p in _members) p.id};
        final add = [for (final p in page) if (!have.contains(p.id)) p];
        if (add.isEmpty) return;
        set(() => _members.addAll(add));
        setState(() {});
      } catch (_) {
      } finally {
        _membersBusy = false;
      }
    });
  }

  Future<void> _manageMembers() async {
    await showGlassSheet(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.7,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Mitglieder · ${_group.memberCount > _members.length ? _group.memberCount : _members.length}', style: LoclType.pageTitle),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: _members.length,
                  itemBuilder: (_, i) {
                    if (i >= _members.length - 5) _moreMembers(set);
                    final p = _members[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: personAvatarOf(p, size: 40),
                      title: Text(p.id == context.store.userId ? '${p.name} (du)' : p.name, style: LoclType.textStrong),
                      subtitle: Text(
                          p.id == _group.ownerId ? 'Gründer' : _hosts.contains(p.id) ? 'Admin' : 'Mitglied',
                          style: LoclType.meta),
                      trailing: p.id == _group.ownerId || p.id == context.store.userId
                          ? null
                          : Builder(
                              builder: (b) => IconButton(
                                tooltip: 'Optionen',
                                icon: const Icon(Icons.more_horiz_rounded),
                                onPressed: () async {
                                  final admin = _hosts.contains(p.id);
                                  final pick = await showGlassMenu<String>(b, [
                                    GlassMenuItem('role', admin ? Icons.remove_moderator_outlined : Icons.add_moderator_outlined,
                                        admin ? 'Admin entfernen' : 'Zum Admin machen'),
                                    if (_isOwner) GlassMenuItem('owner', Icons.workspace_premium_outlined, 'Gruppe übergeben'),
                                    GlassMenuItem('remove', Icons.person_remove_outlined, 'Aus Gruppe entfernen', destructive: true),
                                  ]);
                                  if (pick == null || !mounted) return;
                                  final api = context.store.api;
                                  try {
                                    if (pick == 'owner') {
                                      final ok = await showGlassConfirm(context,
                                          title: '${p.firstName} wird Gründer',
                                          text: 'Du bleibst Admin, kannst die Gruppe danach aber nicht mehr löschen.',
                                          action: 'Übergeben', destructive: false);
                                      if (!ok || !mounted) return;
                                      await api.transferGroup(_group.id, p.id);
                                      if (mounted) Navigator.pop(context);
                                      await _load();
                                      if (mounted) showLoclSnack(context, '${p.firstName} ist jetzt Gründer.');
                                      return;
                                    } else if (pick == 'role') {
                                      await api.setMemberRole(_group.id, p.id, !admin);
                                      set(() => admin ? _hosts.remove(p.id) : _hosts.add(p.id));
                                    } else {
                                      await api.removeMember(_group.id, p.id);
                                      set(() => _members.removeWhere((x) => x.id == p.id));
                                    }
                                    if (mounted) setState(() {});
                                  } catch (e) {
                                    if (mounted) showLoclSnack(context, errorText(e));
                                  }
                                },
                              ),
                            ),
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    _load();
  }

  // ------------------------------------------------------------ Ansicht
  Widget _heading(String title, {VoidCallback? onAll}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 8, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: LoclType.heading.copyWith(fontSize: 19))),
          if (onAll != null) AllLink(onPressed: onAll),
        ]),
      );

  /// "Ihr mögt beide Bouldern" oder "2 Freunde sind drin".
  String? _common(BuildContext context) {
    final store = context.store;
    final fr = _members.where((p) => p.id != store.userId && store.following.contains(p.id)).toList();
    if (fr.isNotEmpty) return fr.length == 1 ? '${fr[0].firstName} ist auch drin' : '${fr[0].firstName} und ${fr.length - 1} weitere Connections sind drin';
    final mine = store.interests;
    final both = groupInterests(_group).where(mine.contains).take(2).toList();
    if (both.isEmpty) return null;
    return 'Ihr mögt beide ${both.join(' und ')}';
  }

  Widget _cover(BuildContext context) {
    final store = context.store;
    final member = store.isMember(_group.id);
    // Der Kopf wächst mit dem Text, statt ihn unter Zurück/Mehr zu schieben
    // (Belal 16.12., "Neu in der Stadt": AUSGEHEN lag unter dem Zurück-Knopf).
    final top = MediaQuery.paddingOf(context).top + 64;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _coverH),
      child: Stack(children: [
        // Ohne eigenes Titelbild: Standardfoto des Themas.
        Positioned.fill(child: GroupPhoto(_group)),
        Positioned.fill(child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              stops: const [0, 0.4, 1],
              colors: [Colors.black.withValues(alpha: 0.35), Colors.black.withValues(alpha: 0.05), Colors.black.withValues(alpha: 0.8)],
            ),
          ),
        )),
        Padding(
          padding: EdgeInsets.fromLTRB(20, top, 20, 18),
          child: ConstrainedBox(
           constraints: BoxConstraints(minHeight: math.max(0, _coverH - top - 18)),
           child: Align(
           alignment: Alignment.bottomLeft,
           child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_group.category != null || _group.womenOnly)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text([if (_group.category != null) _group.category!, if (_group.womenOnly) 'Nur für Frauen'].join(' · ').toUpperCase(), style: LoclType.label.copyWith(color: Colors.white.withValues(alpha: 0.85), letterSpacing: 1.4)),
              ),
            Text(_group.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: LoclType.title.copyWith(fontSize: 30, color: Colors.white, height: 1.05)),
            if (_group.about != null && _group.about!.isNotEmpty) ...[
              const SizedBox(height: 6),
              // 2 statt 3 Zeilen: sonst rutscht die Themen-Zeile unter den
              // Zurück-Knopf (Abschlussprüfung 15.12., "Kaffee & Brunch").
              Text(_group.about!, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: LoclType.text.copyWith(color: Colors.white.withValues(alpha: 0.92), fontSize: 15)),
            ],
            if (_common(context) case final c?) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Text(c, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF111111))),
              ),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: Colors.white),
                    // Build 72: Mitglieder-Bilder blenden weich ein, statt umzuspringen.
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
                      child: _members.isEmpty
                        ? Text(groupSizeText(_group.memberCount), key: const ValueKey('n'), style: LoclType.meta.copyWith(color: Colors.white))
                        : GestureDetector(
                            key: const ValueKey('m'),
                            onTap: () => showPeopleSheet(context, title: 'Mitglieder', people: _members,
                                more: (offset) => context.store.api.groupMembers(_group.id, offset: offset)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              AvatarStack(people: _members, total: _group.memberCount > _members.length ? _group.memberCount : _members.length, size: 30, max: 5),
                              const SizedBox(width: 8),
                              Text(membersText(_group.memberCount > _members.length ? _group.memberCount : _members.length),
                                  style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                            ]),
                          ),
                    ),
                  ),
                ),
              ),
              if (member)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
                  child: Text(_isHost ? 'Admin' : 'Mitglied ✓', style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white)),
                ),
            ]),
          ]),
          ),
          ),
        ),
      ]),
    );
  }

  /// "Leute gesucht" (Belal 14.12.): ersetzt Gruppen-Chat und Schwarzes Brett.
  /// Kein Posten-Knopf hier, das passiert auf der "Alle"-Seite.
  /// Alle Aktivitäten der Gruppe als eigene Seite, Starten oben rechts
  /// (nur Mitglieder), zwei Karten nebeneinander.
  Future<void> _allMeetups(List<LoclMeetup> _) => Navigator.of(context).push(MaterialPageRoute(
        builder: (c) => ListenableBuilder(
          listenable: c.store,
          builder: (c, _) {
            final list = c.store.meetupsForGroup(_group);
            final member = c.store.isMember(_group.id);
            return Scaffold(
              backgroundColor: LoclColors.cream,
              appBar: loclAppBar('Aktivitäten', background: LoclColors.cream, actions: [
                if (member) AddButtonRound(label: 'Aktivität starten', onPressed: () => startMeetupAnywhere(context, group: _group)),
              ]),
              body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
                if (list.isEmpty)
                  EmptyCard(title: 'Gerade nichts geplant', action: member ? 'Aktivität starten' : null, onAction: member ? () => startMeetupAnywhere(context, group: _group) : null),
                for (var i = 0; i < list.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(child: MeetupTile(meetup: list[i])),
                        const SizedBox(width: 10),
                        Expanded(child: i + 1 < list.length ? MeetupTile(meetup: list[i + 1]) : const SizedBox()),
                      ]),
                    ),
                  ),
              ]),
            );
          },
        ),
      ));

  Future<void> _allPlaces() => showGlassSheet(
        context,
        builder: (c) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Spots der Gruppe', style: LoclType.pageTitle),
            const SizedBox(height: 6),
            for (final (sp, n) in _places)
              ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () {
                  Navigator.pop(c);
                  LoclRoutes.spot(context, sp);
                },
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 48, height: 48,
                    child: context.store.coverFor(sp) != null
                        ? NetImage(context.store.coverFor(sp)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SpotFallback(sp))
                        : SpotFallback(sp),
                  ),
                ),
                title: Text(sp.name, style: LoclType.textStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(n > 0 ? '$n aus der Gruppe waren hier' : sp.categoryLabel, style: LoclType.meta),
              ),
          ]),
        ),
      );

  /// Platzhalter für Events und Lieblingsorte, solange die Gruppe lädt.
  /// Aktivitäten kommen aus dem Speicher und stehen sofort da (Build 72).
  Widget _loadingBody() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SkeletonBox(width: 180, height: 20, radius: 8),
          const SizedBox(height: 12),
          SizedBox(
            height: 150,
            // Senior-Check 14.12.: 3 x 140 px passten nicht auf schmale
            // Bildschirme (12 px Überlauf). Wie die echte Reihe: rechts abgeschnitten.
            child: ListView(scrollDirection: Axis.horizontal, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, children: [
              for (var i = 0; i < 3; i++)
                const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: SizedBox(
                    width: 130,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SkeletonBox(width: 130, height: 96, radius: 16),
                      SizedBox(height: 8),
                      SkeletonBox(width: 90, height: 12, radius: 6),
                      SizedBox(height: 6),
                      SkeletonBox(width: 60, height: 10, radius: 5),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      );

  Future<void> _openChat() async {
    if (!context.store.isMember(_group.id)) return _join();
    await LoclRoutes.groupChat(context, _group);
    if (mounted) _load();
  }

  /// Belal 19.12.: Gruppen-Chat ist zurück. Karte mit dem Chat-Muster,
  /// zeigt die letzte Nachricht. Nicht-Mitglieder sehen, dass es ihn gibt,
  /// und kommen über "Beitreten" rein. Nachrichten bleiben 6 Stunden.
  Widget _chatCard(bool member) {
    final store = context.store;
    final last = member ? _lastMsg : null;
    final sub = !member
        ? 'Tritt bei, um mitzuschreiben'
        : last == null
            ? 'Noch ruhig hier. Schreib einfach was rein.'
            : '${last.sender.id == store.userId ? 'Du' : last.sender.firstName}: ${plainMessage(last.body)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Semantics(
        button: true,
        label: 'Gruppen-Chat öffnen',
        child: Pressable(
          onTap: _openChat,
          child: Container(
            height: 76,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: LoclColors.line),
            ),
            child: ChatBackdrop(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle),
                    child: Icon(DaleIcons.chat, color: LoclColors.pureWhite, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Gruppen-Chat', style: LoclType.textStrong.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
                    ]),
                  ),
                  Icon(member ? Icons.chevron_right_rounded : Icons.lock_outline_rounded, color: LoclColors.grey),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final member = store.isMember(_group.id);
    final top = MediaQuery.paddingOf(context).top;
    final meetups = store.meetupsForGroup(_group);
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        ListView(controller: _scroll, padding: EdgeInsets.zero, children: [
          _cover(context),
          _chatCard(member),
          // Belal 14.12.: beim Nachladen Platzhalter statt kurz leerer Seite.
          ...[
          // K16: Mitglieder sehen zuerst den Chat, dort passiert die Gruppe.
          // Aktivitäten (für Nicht-Mitglieder zuerst), mit dem einen Plus.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
            child: Row(children: [
              Expanded(
                child: Text(meetups.isEmpty ? 'Aktivitäten' : '${meetups.length} ${meetups.length == 1 ? 'Aktivität' : 'Aktivitäten'} offen',
                    style: LoclType.heading.copyWith(fontSize: 19)),
              ),
              // Belal 14.12.: rechts "Alle", Starten erst auf der Alle-Seite.
              AllLink(onPressed: () => _allMeetups(meetups)),
            ]),
          ),
          if (meetups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: EmptyCard(
                  title: 'Gerade nichts geplant',
                  action: member ? 'Aktivität starten' : null,
                  onAction: member ? () => startMeetupAnywhere(context, group: _group) : null),
            )
          else
            MeetupRow(meetups: meetups, onAll: () => _allMeetups(meetups)),
          // Chat: für Nicht-Mitglieder angedeutet, nach den Aktivitäten.
          LoadReveal(
            loading: _loading,
            placeholder: _loadingBody(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_events.isNotEmpty) ...[
            _heading('Events'),
            SwipeCards(
              count: _events.length,
              height: 150,
              fraction: 0.88,
              itemBuilder: (_, i) => EventCard(event: _events[i], spot: store.spot(_events[i].spotId), going: store.isGoing(_events[i].id), live: _events[i].isLive(store.now)),
            ),
          ],
          if (_places.isNotEmpty) ...[
            _heading('Lieblingsorte der Gruppe', onAll: _places.length > 10 ? _allPlaces : null),
            SizedBox(
              height: 150,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final (sp, n) in _places.take(10))
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Pressable(
                        onTap: () => LoclRoutes.spot(context, sp),
                        child: SizedBox(
                          width: 130,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              height: 96, width: 130, clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(color: spotTileColor, borderRadius: BorderRadius.circular(16)),
                              child: store.coverFor(sp) == null ? SpotFallback(sp, iconSize: 28) : NetImage(store.coverFor(sp)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SpotFallback(sp, iconSize: 28)),
                            ),
                            const SizedBox(height: 6),
                            Text(sp.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14)),
                            Text(n > 0 ? '$n waren hier' : sp.categoryLabel, maxLines: 1, style: LoclType.meta),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
            ]),
          ),
          ],
          SizedBox(height: member ? 40 : 120),
        ]),
        // Eingeklappter Kopf beim Scrollen (wie Spot-Seite): Name auf Milchglas.
        Positioned(
          left: 0, right: 0, top: 0,
          child: IgnorePointer(
            ignoring: !_collapsed,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: _collapsed ? 1 : 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    height: top + 60,
                    padding: EdgeInsets.fromLTRB(70, top, 70, 0),
                    alignment: Alignment.center,
                    color: LoclColors.white.withValues(alpha: 0.85),
                    child: Text(_group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.pageTitle),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(left: 14, top: top + 8, child: BackButtonRound(glass: !_collapsed)),
        Positioned(
          right: 14, top: top + 8,
          child: Builder(
            builder: (b) => RoundIconButton(icon: Icons.more_horiz_rounded, label: 'Mehr', glass: !_collapsed, onPressed: () => _menu(b)),
          ),
        ),
        if (!member)
          Positioned(
            left: 16, right: 16, bottom: MediaQuery.paddingOf(context).bottom + 12,
            child: LoclButton(label: 'Beitreten', icon: Icons.group_add_rounded, expand: true, onPressed: _join),
          ),
      ]),
    );
  }
}

