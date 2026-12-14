import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/chat_backdrop.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import '../widgets/report_sheet.dart';

/// Mini-Chat einer Aktivität: alle, die zugesagt haben, plus Ersteller.
/// Lädt alle paar Sekunden nach, solange er offen ist.
class MeetupChatScreen extends StatefulWidget {
  const MeetupChatScreen({super.key, required this.meetup});
  final LoclMeetup meetup;

  static Future<void> open(BuildContext context, LoclMeetup m) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => MeetupChatScreen(meetup: m)));

  @override
  State<MeetupChatScreen> createState() => _MeetupChatScreenState();
}

class _MeetupChatScreenState extends State<MeetupChatScreen> {
  final _text = TextEditingController();
  List<ChatMessage>? _msgs;
  Timer? _poll;
  bool _sending = false;
  LoclStore? _store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _store = context.store;
      _store!.api.markMeetupRead(widget.meetup.id).catchError((_) {});
      _load();
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    final st = _store;
    if (st != null) {
      st.api.markMeetupRead(widget.meetup.id).then((_) => st.loadBadge()).catchError((_) {});
    }
    _text.dispose();
    super.dispose();
  }

  Future<void> _actions(BuildContext bubble, ChatMessage msg, bool mine) async {
    HapticFeedback.mediumImpact();
    final pick = await showGlassMenu<String>(bubble, [
      const GlassMenuItem('copy', Icons.copy_rounded, 'Kopieren'),
      if (mine) const GlassMenuItem('delete', Icons.delete_outline_rounded, 'Löschen', destructive: true),
    ], width: 200);
    if (!mounted || pick == null) return;
    if (pick == 'copy') {
      await Clipboard.setData(ClipboardData(text: msg.body));
      HapticFeedback.selectionClick();
      return;
    }
    final ok = await showGlassConfirm(context, title: 'Nachricht löschen?', text: 'Sie wird für alle im Chat gelöscht.', action: 'Löschen');
    if (ok != true || !mounted) return;
    final before = _msgs;
    setState(() => _msgs = [for (final x in _msgs ?? const <ChatMessage>[]) if (x.id != msg.id) x]);
    try {
      await context.store.api.deleteMessage(msg.id, 'meetup');
    } catch (_) {
      if (!mounted) return;
      setState(() => _msgs = before);
      showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  Future<void> _load() async {
    try {
      final m = await context.store.api.meetupMessages(widget.meetup.id);
      if (mounted) setState(() => _msgs = m);
    } catch (_) {
      if (mounted && _msgs == null) setState(() => _msgs = []);
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    setState(() => _sending = true);
    HapticFeedback.lightImpact();
    try {
      await context.store.api.sendMeetupMessage(widget.meetup.id, t);
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = widget.meetup;
    final live = [...store.meetups, ...store.allMeetups, ...store.gesuche].where((x) => x.id == m.id).firstOrNull ?? m;
    final msgs = _msgs;
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar(m.activity ?? 'Aktivität', actions: [
        RoundIconButton(
          icon: Icons.flag_outlined,
          label: 'Aktivität melden',
          onPressed: () => reportContent(context, type: 'meetup', id: m.id, what: 'Aktivität'),
        ),
      ]),
      body: Column(children: [
        // Kopf (Belal 14.12.): Aktivität als Karte zum Antippen, darunter
        // die Mitglieder wie bei WhatsApp.
        _ChatHead(meetup: live, onMembers: () => showChatMembers(context, live)),
        const Divider(height: 1),
        Expanded(
          child: ChatBackdrop(child: msgs == null
              ? const SingleChildScrollView(child: SkeletonList(count: 6))
              : msgs.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text('Sagt kurz Hallo und wo ihr euch trefft.',
                            textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 15)),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      itemCount: msgs.length,
                      itemBuilder: (_, i) {
                        final msg = msgs[msgs.length - 1 - i];
                        final mine = msg.sender.id == store.userId;
                        return Align(
                          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                              if (!mine) ...[
                                GestureDetector(onTap: () => LoclRoutes.person(context, msg.sender), child: personAvatarOf(msg.sender, size: 28)),
                                const SizedBox(width: 6),
                              ],
                              ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.7),
                                child: Builder(
                                  builder: (bubble) => GestureDetector(
                                    // Langes Drücken wie in Chat-Apps: Kopieren, eigene löschen.
                                    onLongPress: () => _actions(bubble, msg, mine),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: mine ? LoclColors.myBubble : ChatBackdrop.otherBubble,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        if (!mine) Text(msg.sender.firstName, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700)),
                                        Text(msg.body, style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.ink)),
                                      ]),
                                    ),
                                  ),
                                ),
                              ),
                            ]),
                          ),
                        );
                      },
                    )),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: loclInput('Nachricht', hint: 'Nachricht an alle').copyWith(counterText: '', isDense: true),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Senden',
                style: IconButton.styleFrom(backgroundColor: LoclColors.ink),
                onPressed: _sending ? null : _send,
                icon: Icon(Icons.arrow_upward_rounded, color: LoclColors.white),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _ChatHead extends StatelessWidget {
  const _ChatHead({required this.meetup, required this.onMembers});
  final LoclMeetup meetup;
  final VoidCallback onMembers;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = meetup;
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final img = m.imageUrl ?? (spot == null ? null : store.coverFor(spot));
    final people = [m.host, ...m.joiners];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Material(
        color: LoclColors.ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              showMeetup(context, m);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: Stack(fit: StackFit.expand, children: [
                      Container(
                        color: activityColor(m.activity),
                        child: Icon(activityIcon(m.activity ?? ''), size: 24, color: const Color(0xFF111111)),
                      ),
                      if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                    ]),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.activity ?? (m.isGesuch ? 'Leute gesucht' : 'Aktivität'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(meetupWhenWhere(context, m), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 13)),
                  ]),
                ),
                Text('Ansehen', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                Icon(Icons.chevron_right_rounded, size: 20, color: LoclColors.grey),
              ]),
            ),
          ),
          Divider(height: 1, indent: 10, endIndent: 10, color: LoclColors.ink.withValues(alpha: 0.08)),
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onMembers();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
              child: Row(children: [
                LoclAvatarStack(
                  size: 26,
                  avatars: [for (final p in people.take(5)) personAvatarOf(p, size: 26)],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    people.map((p) => p.id == store.userId ? 'Du' : p.firstName).join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(fontSize: 13),
                  ),
                ),
                Text(plural(people.length, 'Mitglied', 'Mitglieder'),
                    style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                Icon(Icons.chevron_right_rounded, size: 20, color: LoclColors.grey),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Mitglieder eines Aktivitäts-Chats wie bei WhatsApp: Liste mit Bild, Name,
/// "Gestartet" beim Ersteller; Tippen öffnet das Profil.
Future<void> showChatMembers(BuildContext context, LoclMeetup m) => showGlassSheet(
      context,
      builder: (c) {
        final store = context.store;
        final people = [m.host, ...m.joiners];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(plural(people.length, 'Mitglied', 'Mitglieder'), style: LoclType.pageTitle),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
                child: ListView(shrinkWrap: true, children: [
                  for (final p in people)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: personAvatarOf(p, size: 44),
                      title: Text(p.id == store.userId ? 'Du' : p.displayName, style: LoclType.textStrong),
                      subtitle: p.username == null ? null : Text(p.handle, style: LoclType.meta),
                      trailing: p.id == m.host.id
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
                              child: Text('Gestartet', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                            )
                          : null,
                      onTap: p.id == store.userId
                          ? null
                          : () {
                              Navigator.pop(c);
                              LoclRoutes.person(context, p);
                            },
                    ),
                ]),
              ),
            ]),
          ),
        );
      },
    );

/// Nach dem Treffen ("Wie war's?"): Moment posten und mit den Leuten in
/// Kontakt bleiben (gegenseitig folgen = Freunde).
Future<void> showMeetupAfter(BuildContext context, LoclMeetup m) => showGlassSheet(
      context,
      builder: (c) => ListenableBuilder(
        listenable: context.store,
        builder: (c, _) {
          final store = context.store;
          final others = [m.host, ...m.joiners].where((p) => p.id != store.userId).toList();
          final open = others.where((p) => !store.isFollowing(p.id)).toList();
          final spot = m.spotId == null ? null : store.spot(m.spotId!);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Wie war ${m.activity ?? 'eure Aktivität'}?', style: LoclType.pageTitle),
                const SizedBox(height: 4),
                Text('Teil ein Foto davon und bleib mit den Leuten in Kontakt.', style: LoclType.meta.copyWith(fontSize: 14)),
                const SizedBox(height: 14),
                LoclButton(
                  label: 'Foto als Moment posten',
                  icon: DaleIcons.camera,
                  expand: true,
                  onPressed: () {
                    Navigator.pop(c);
                    LoclRoutes.camera(context, spot: spot);
                  },
                ),
                const SizedBox(height: 10),
                // Texte-Review 13.12.: aus einem Treffen das nächste machen.
                LoclButton(
                  label: 'Nochmal treffen',
                  icon: Icons.replay_rounded,
                  variant: LoclButtonVariant.soft,
                  expand: true,
                  onPressed: () {
                    Navigator.pop(c);
                    startMeetup(context, spot, activity: m.activity);
                  },
                ),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: Text('In Kontakt bleiben?', style: LoclType.textStrong)),
                    if (open.length > 1)
                      TextButton(
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          for (final p in open) {
                            await store.toggleFollow(p.id);
                          }
                        },
                        child: Text('Allen folgen', style: LoclType.textStrong.copyWith(fontSize: 14)),
                      ),
                  ]),
                  Text('Folgt ihr euch gegenseitig, seid ihr Freunde und seht, was die anderen vorhaben.',
                      style: LoclType.meta.copyWith(fontSize: 13)),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.35),
                    child: ListView(shrinkWrap: true, children: [
                      for (final p in others)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: personAvatarOf(p, size: 40),
                          title: Text(p.displayName, style: LoclType.textStrong),
                          subtitle: p.username == null ? null : Text(p.handle, style: LoclType.meta),
                          trailing: LoclButton(
                            label: store.isFollowing(p.id) ? 'Folgst du' : 'Folgen',
                            height: 34,
                            variant: store.isFollowing(p.id) ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              store.toggleFollow(p.id);
                            },
                          ),
                        ),
                    ]),
                  ),
                ],
              ]),
            ),
          );
        },
      ),
    );
