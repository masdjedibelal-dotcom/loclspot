import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../data/interests.dart';
import '../widgets/text_prompt.dart';
import '../widgets/spot_map.dart';
import '../widgets/home_parts.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/avatar_stack.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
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
  List<ChatMessage> _chat = [];
  List<(LoclSpot, int)> _places = [];
  List<LoclPerson> _members = [];
  Set<String> _hosts = {};
  bool _loading = true;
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
      final g = await store.api.group(_group.id);
      final ev = await store.api.eventsForGroup(_group.id);
      final chat = store.isMember(_group.id) ? await store.api.groupMessages(_group.id, window: const Duration(days: 7)).catchError((_) => <ChatMessage>[]) : <ChatMessage>[];
      final members = await store.api.groupMembers(_group.id).catchError((_) => <LoclPerson>[]);
      final hosts = await store.api.groupHosts(_group.id).catchError((_) => <String>{});
      await store.fetchSpots(ev.map((e) => e.spotId).toList());
      await store.ensureInfo([for (final e in ev) if (store.spot(e.spotId) != null) store.spot(e.spotId)!]);
      // "Ihre Orte": wo Mitglieder oft sind, plus Spots ihrer Aktivitäten.
      final gs = await store.api.groupSpots(_group.id).catchError((_) => <(String, int)>[]);
      final ids = [for (final r in gs) r.$1, for (final m in store.meetupsForGroup(_group)) if (m.spotId != null) m.spotId!];
      await store.fetchSpots(ids.toSet().toList());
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
        _chat = chat;
        _places = places.where((p) => p.$1.hasName).toList();
        _members = members;
        _hosts = hosts;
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

  void _share() => SharePlus.instance.share(ShareParams(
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
              minLines: 2,
              maxLines: 5,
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

  Future<void> _manageMembers() async {
    await showGlassSheet(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.7,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Mitglieder · ${_members.length}', style: LoclType.pageTitle),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(children: [
                  for (final p in _members)
                    ListTile(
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
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
    _load();
  }

  // ------------------------------------------------------------ Ansicht
  Widget _heading(String title, {VoidCallback? onAll, VoidCallback? onPost}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 8, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: LoclType.heading.copyWith(fontSize: 19))),
          if (onAll != null)
            TextButton(onPressed: onAll, child: Text('Alle', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14))),
          if (onPost != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: LoclButton(label: 'Posten', icon: Icons.add_rounded, onPressed: onPost),
            ),
        ]),
      );

  /// "Ihr mögt beide Bouldern" oder "2 Freunde sind drin".
  String? _common(BuildContext context) {
    final store = context.store;
    final fr = _members.where((p) => p.id != store.userId && store.following.contains(p.id)).toList();
    if (fr.isNotEmpty) return fr.length == 1 ? '${fr[0].firstName} ist auch drin' : '${fr[0].firstName} und ${fr.length - 1} ${fr.length == 2 ? 'Freund' : 'Freunde'} sind drin';
    final mine = store.interests;
    final both = groupInterests(_group).where(mine.contains).take(2).toList();
    if (both.isEmpty) return null;
    return 'Ihr mögt beide ${both.join(' und ')}';
  }

  Widget _cover(BuildContext context) {
    final store = context.store;
    final member = store.isMember(_group.id);
    return SizedBox(
      height: _coverH,
      child: Stack(fit: StackFit.expand, children: [
        // Ohne Titelbild: Farbe und Symbol des Themas (wie Pins und Karten).
        Container(
          color: placeColors(groupTheme(_group)).$1,
          alignment: const Alignment(0.7, -0.3),
          child: Icon(groupTheme(_group) == 'other' ? DaleIcons.groups : categoryIcon(groupTheme(_group)),
              size: 120, color: placeColors(groupTheme(_group)).$2.withValues(alpha: 0.35)),
        ),
        if (_group.coverUrl != null) NetImage(_group.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              stops: const [0, 0.4, 1],
              colors: [Colors.black.withValues(alpha: 0.35), Colors.black.withValues(alpha: 0.05), Colors.black.withValues(alpha: 0.8)],
            ),
          ),
        ),
        Positioned(
          left: 20, right: 20, bottom: 18,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_group.category != null || _group.womenOnly)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text([if (_group.category != null) _group.category!, if (_group.womenOnly) 'Nur für Frauen'].join(' · ').toUpperCase(), style: LoclType.label.copyWith(color: Colors.white.withValues(alpha: 0.85), letterSpacing: 1.4)),
              ),
            Text(_group.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: LoclType.title.copyWith(fontSize: 30, color: Colors.white, height: 1.05)),
            if (_group.about != null && _group.about!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(_group.about!, maxLines: 3, overflow: TextOverflow.ellipsis,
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
                    child: _members.isEmpty
                        ? Text(membersText(_group.memberCount), style: LoclType.meta.copyWith(color: Colors.white))
                        : GestureDetector(
                            onTap: () => showPeopleSheet(context, title: 'Mitglieder', people: _members),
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
              if (member)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
                  child: Text(_isHost ? 'Admin' : 'Mitglied ✓', style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white)),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }

  /// Schwarzes Brett statt Gruppen-Chat (Belal 14.12.): "Wer hätte Lust …?"
  /// oder "Suche …". Andere tippen "Ich auch" oder antworten privat.
  /// Ein Aufruf bleibt 7 Tage. Aktivitäten bleiben, wie sie sind.
  static const _meToo = '🙋';

  List<ChatMessage> get _posts => [for (final m in _chat.reversed) if (m.replyTo == null && m.body.trim().isNotEmpty) m];

  Future<void> _post() async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    final r = await showTextPrompt(context,
        title: 'Ans Brett', label: 'Was suchst du?', hint: 'Wer hätte Lust auf … / Suche Leute für …', action: 'Posten', maxLength: 200);
    if (r == null || r.$1.trim().isEmpty || !mounted) return;
    try {
      await context.store.api.sendGroupMessage(_group.id, r.$1.trim());
      await _load();
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  Future<void> _toggleMeToo(ChatMessage m) async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    final on = m.myReaction == _meToo;
    final n = (m.reactions[_meToo] ?? 0) + (on ? -1 : 1);
    setState(() {
      _chat = [
        for (final x in _chat)
          x.id == m.id
              ? ChatMessage(id: x.id, sender: x.sender, body: x.body, createdAt: x.createdAt, readAt: x.readAt, imageUrl: x.imageUrl,
                  reactions: {...x.reactions, _meToo: n < 0 ? 0 : n}, myReaction: on ? null : _meToo, editedAt: x.editedAt, replyTo: x.replyTo)
              : x,
      ];
    });
    try {
      await context.store.api.reactMessage(m.id, 'group', on ? null : _meToo);
    } catch (_) {}
  }

  Future<void> _replyTo(ChatMessage m) async {
    if (!await ensureSignedIn(context)) return;
    if (mounted) LoclRoutes.dm(context, m.sender);
  }

  Widget _postCard(ChatMessage m) {
    final store = context.store;
    final mine = m.sender.id == store.userId;
    final n = m.reactions[_meToo] ?? 0;
    final on = m.myReaction == _meToo;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          GestureDetector(onTap: mine ? null : () => LoclRoutes.person(context, m.sender), child: personAvatarOf(m.sender, size: 28)),
          const SizedBox(width: 8),
          Text(mine ? 'Du' : m.sender.firstName, style: LoclType.textStrong.copyWith(fontSize: 13)),
          Text(' · ${_ago(m.createdAt)}', style: LoclType.meta.copyWith(fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        Text(plainMessageForGroup(m.body), style: LoclType.heading.copyWith(fontSize: 18, height: 1.25)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Text(n == 0 ? (mine ? 'Noch keiner' : '') : (n == 1 ? '1 hätte auch Lust' : '$n hätten auch Lust'),
                style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.ink)),
          ),
          if (!mine) ...[
            TextButton(
              onPressed: () => _replyTo(m),
              child: Text('Antworten', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.grey)),
            ),
            const SizedBox(width: 4),
            LoclButton(
              label: on ? 'Ich auch ✓' : 'Ich auch',
              variant: on ? LoclButtonVariant.soft : LoclButtonVariant.primary,
              onPressed: () => _toggleMeToo(m),
            ),
          ],
        ]),
      ]),
    );
  }

  String _ago(DateTime t) {
    final d = context.store.now.difference(t);
    if (d.inMinutes < 60) return 'vor ${d.inMinutes < 1 ? 1 : d.inMinutes} Min.';
    if (d.inHours < 24) return 'vor ${d.inHours} Std.';
    return d.inDays == 1 ? 'gestern' : 'vor ${d.inDays} Tagen';
  }

  Widget _board(BuildContext context) {
    final store = context.store;
    final member = store.isMember(_group.id);
    final posts = _posts;
    if (!member) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            Text('Tritt bei, um zu sehen, wer gerade Leute sucht.', textAlign: TextAlign.center, style: LoclType.textStrong),
            const SizedBox(height: 12),
            LoclButton(label: 'Beitreten', icon: Icons.group_add_rounded, onPressed: _join),
          ]),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (posts.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(20)),
            child: Text('Noch nichts am Brett.', style: LoclType.textStrong.copyWith(fontSize: 14)),
          ),
        for (final m in posts.take(4)) _postCard(m),
        if (posts.length > 4)
          TextButton(
            onPressed: () => showGlassSheet(
              context,
              builder: (c) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), shrinkWrap: true, children: [
                Text('Wer hat Lust?', style: LoclType.pageTitle),
                const SizedBox(height: 10),
                for (final m in posts) _postCard(m),
              ]),
            ),
            child: Text('Alle ${posts.length} ansehen', style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
          ),
      ]),
    );
  }

  Future<void> _allMeetups(List<LoclMeetup> list) => showGlassSheet(
        context,
        builder: (c) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Aktivitäten', style: LoclType.pageTitle),
            const SizedBox(height: 10),
            for (final m in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: MeetupCard(meetup: m, width: null)),
          ]),
        ),
      );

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

  /// Platzhalter für Chat, Aktivitäten und Spots, solange die Gruppe lädt.
  Widget _loadingBody() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SkeletonBox(width: 140, height: 20, radius: 8),
          const SizedBox(height: 12),
          const SkeletonBox(height: 120, radius: 22),
          const SizedBox(height: 26),
          const SkeletonBox(width: 120, height: 20, radius: 8),
          const SizedBox(height: 12),
          const Row(children: [
            Expanded(child: SkeletonBox(height: 150, radius: 20)),
            SizedBox(width: 10),
            Expanded(child: SkeletonBox(height: 150, radius: 20)),
          ]),
          const SizedBox(height: 26),
          const SkeletonBox(width: 100, height: 20, radius: 8),
          const SkeletonList(count: 3, square: true, padding: EdgeInsets.only(top: 12)),
        ]),
      );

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
          // Belal 14.12.: beim Nachladen Platzhalter statt kurz leerer Seite.
          if (_loading) _loadingBody() else ...[
          // K16: Mitglieder sehen zuerst den Chat, dort passiert die Gruppe.
          if (member) ...[_heading('Wer hat Lust?', onPost: _post), _board(context)],
          // Aktivitäten (für Nicht-Mitglieder zuerst), mit dem einen Plus.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
            child: Row(children: [
              Expanded(
                child: Text(meetups.isEmpty ? 'Aktivitäten' : '${meetups.length} ${meetups.length == 1 ? 'Aktivität' : 'Aktivitäten'} offen',
                    style: LoclType.heading.copyWith(fontSize: 19)),
              ),
              if (member)
                Semantics(
                  button: true,
                  label: 'Aktivität starten',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => startMeetupAnywhere(context, group: _group),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: LoclColors.pink,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))],
                      ),
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
                    ),
                  ),
                ),
            ]),
          ),
          if (meetups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: const Color(0xFFFFD6E4), borderRadius: BorderRadius.circular(14)),
                child: Text(member ? 'Gerade nichts geplant. Starte du was.' : 'Gerade nichts geplant.',
                    style: LoclType.textStrong.copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            )
          else ...[
            for (final m in meetups.take(4))
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: ActivityJoinCard(m: m)),
            if (meetups.length > 4)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _allMeetups(meetups),
                    style: TextButton.styleFrom(foregroundColor: LoclColors.ink, padding: EdgeInsets.zero),
                    child: Text('Alle ${meetups.length} Aktivitäten', style: LoclType.textStrong.copyWith(fontSize: 14, decoration: TextDecoration.underline)),
                  ),
                ),
              ),
          ],
          // Chat: für Nicht-Mitglieder angedeutet, nach den Aktivitäten.
          if (!member) ...[_heading('Wer hat Lust?'), _board(context)],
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
            _heading('Spots der Gruppe', onAll: _places.length > 10 ? _allPlaces : null),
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
                              child: store.coverFor(sp) == null ? null : NetImage(store.coverFor(sp)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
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

/// Text für die Chat-Vorschau (Fotos und Einladungen lesbar).
String plainMessageForGroup(String body) {
  final m = RegExp(r'\n?⟦spot:[^⟧]*⟧').firstMatch(body);
  if (m == null) return body;
  final t = body.replaceFirst(m.group(0)!, '').trim();
  return t.isEmpty ? '📍 Spot' : '📍 $t';
}
