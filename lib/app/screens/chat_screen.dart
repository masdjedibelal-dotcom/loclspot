import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/invite.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/auth_gate.dart';
import '../widgets/report_sheet.dart';
import 'shell_screen.dart';

/// Chat-Verlauf für eine Gruppe oder eine Direktnachricht.
/// Lädt alle paar Sekunden neu, solange der Chat offen ist.
class ChatScreen extends StatefulWidget {
  const ChatScreen.dm({super.key, required LoclPerson this.partner})
      : group = null;
  const ChatScreen.group({super.key, required LoclGroup this.group})
      : partner = null;
  final LoclPerson? partner;
  final LoclGroup? group;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<ChatMessage> _messages = [];
  bool _loading = true;
  bool _sending = false;
  bool _emojis = false;
  static const _quick = ['❤️', '😂', '👍', '😮', '🔥', '🙏'];
  static const _bar = [
    '😀',
    '😂',
    '😍',
    '🥳',
    '😎',
    '🤔',
    '🙌',
    '👋',
    '🍻',
    '☕️',
    '🍕',
    '🌞',
    '🎉',
    '📍',
    '❤️',
    '🔥',
    '👍',
    '🙏'
  ];
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final api = context.store.api;
    try {
      final list = widget.partner != null
          ? await api.conversation(widget.partner!.id)
          : await api.groupMessages(widget.group!.id);
      if (widget.partner != null)
        unawaited(api.markRead(widget.partner!.id).catchError((_) {}));
      if (!mounted) return;
      final grew = list.length != _messages.length;
      setState(() {
        _messages = list;
        _loading = false;
      });
      if (force) return;
      if (grew) _toEnd();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients)
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    final api = context.store.api;
    try {
      widget.partner != null
          ? await api.sendDm(widget.partner!.id, body)
          : await api.sendGroupMessage(widget.group!.id, body);
      _text.clear();
      await _load();
    } catch (_) {
      if (!mounted) return;
      final me = context.store.userId;
      final waiting = widget.partner != null &&
          _messages.any((m) => m.sender.id == me) &&
          !_messages.any((m) => m.sender.id != me);
      showLoclSnack(
          context,
          waiting
              ? 'Du kannst weiterschreiben, sobald ${widget.partner!.firstName} antwortet oder dir folgt.'
              : 'Nachricht konnte nicht gesendet werden.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String get _kind => widget.partner != null ? 'dm' : 'group';

  /// Reaktionen wie bei WhatsApp oder iMessage: Emoji-Leiste direkt über
  /// der gedrückten Nachricht, darunter Kopieren und Melden.
  Future<void> _react(ChatMessage m, {Offset? at, String? quick}) async {
    final mine = m.sender.id == context.store.userId;
    final pick = quick ?? await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Schließen',
      barrierColor: const Color(0x55111111),
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (ctx, _, __) {
        final size = MediaQuery.sizeOf(ctx);
        final y = (at?.dy ?? size.height / 2).clamp(120.0, size.height - 200.0);
        return Stack(children: [
          Positioned(
            top: y - 72, left: 16, right: 16,
            child: Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Material(
                color: LoclColors.white,
                elevation: 8,
                shadowColor: const Color(0x33111111),
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final e in _quick)
                      Semantics(
                        button: true, label: 'Mit $e reagieren', selected: m.myReaction == e, excludeSemantics: true,
                        child: GestureDetector(
                          onTap: () => Navigator.pop(ctx, e),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: m.myReaction == e ? LoclColors.lilac : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                            child: Text(e, style: const TextStyle(fontSize: 28)),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          Positioned(
            top: y + 12, left: 16, right: 16,
            child: Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Material(
                color: LoclColors.white,
                elevation: 8,
                shadowColor: const Color(0x33111111),
                borderRadius: BorderRadius.circular(16),
                child: IntrinsicWidth(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _popItem(ctx, Icons.copy_rounded, 'Kopieren', '__copy'),
                    if (!mine) _popItem(ctx, Icons.flag_outlined, 'Melden', '__report'),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      },
      transitionBuilder: (_, a, __, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: child),
      ),
    );
    if (pick == '__copy') {
      await Clipboard.setData(ClipboardData(text: parseInvite(m.body).$1));
      if (mounted) showLoclSnack(context, 'Kopiert.');
      return;
    }
    if (pick == null || !mounted) return;
    if (pick == '__report') {
      return reportContent(context,
          type: _kind == 'dm' ? 'direct_message' : 'group_message',
          id: m.id,
          what: 'Nachricht');
    }
    try {
      await context.store.api
          .reactMessage(m.id, _kind, pick == m.myReaction ? null : pick);
      await _load(force: true);
    } catch (_) {
      if (mounted)
        showLoclSnack(context, 'Das klappt gerade nicht. Versuch es gleich nochmal.');
    }
  }

  Widget _popItem(BuildContext ctx, IconData icon, String label, String value) => InkWell(
        onTap: () => Navigator.pop(ctx, value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Expanded(child: Text(label, style: LoclType.textStrong.copyWith(fontSize: 15))),
            const SizedBox(width: 24),
            Icon(icon, size: 20, color: LoclColors.ink),
          ]),
        ),
      );

  Future<void> _sendPhoto() async {
    final file = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 1400, imageQuality: 82);
    if (file == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.length > 10 * 1024 * 1024) {
        if (mounted) showLoclSnack(context, 'Das Foto ist zu groß (max. 10 MB).');
        return;
      }
      final mime =
          file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      await context.store.api.sendChatImage(
          groupId: widget.group?.id,
          partnerId: widget.partner?.id,
          bytes: bytes,
          mime: mime);
      await _load(force: true);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Foto konnte nicht gesendet werden.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _menu(String choice) async {
    if (choice == 'report') {
      return widget.partner != null
          ? reportContent(context, type: 'profile', id: widget.partner!.id, what: 'Person')
          : reportContent(context, type: 'group', id: widget.group!.id, what: 'Gruppe');
    }
    if (choice == 'block' && widget.partner != null) {
      final done = await blockPerson(context, id: widget.partner!.id, name: widget.partner!.firstName);
      if (done && mounted) Navigator.maybePop(context);
    }
  }

  /// Nachrichtenanfrage: Jemand, dem ich nicht folge, hat geschrieben, und ich habe noch nicht geantwortet.
  bool get _isRequest {
    final p = widget.partner;
    if (p == null || _messages.isEmpty) return false;
    final me = context.store.userId;
    return !context.store.isFollowing(p.id) && !_messages.any((m) => m.sender.id == me);
  }

  Widget _requestBanner() {
    final p = widget.partner!;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Nachrichtenanfrage', style: LoclType.textStrong),
        const SizedBox(height: 4),
        Text('Du folgst ${p.firstName} nicht. Antworte nur, wenn du die Person kennst. Triff dich nur an öffentlichen Orten.',
            style: LoclType.meta.copyWith(fontSize: 14, color: LoclColors.ink)),
        const SizedBox(height: 8),
        Row(children: [
          TextButton(onPressed: () => _menu('block'), child: const Text('Blockieren')),
          TextButton(onPressed: () => _menu('report'), child: const Text('Melden')),
        ]),
      ]),
    );
  }

  String _time(DateTime t) {
    final now = DateTime.now();
    final hm =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (t.year == now.year && t.month == now.month && t.day == now.day)
      return hm;
    return '${t.day}.${t.month}. $hm';
  }

  /// Mitglieder der Gruppe: Tipp öffnet das Profil (dort folgen/schreiben).
  Future<void> _showMembers(LoclGroup g) async {
    final store = context.store;
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: LoclColors.white,
      builder: (c) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.6,
          child: FutureBuilder<List<LoclPerson>>(
            future: store.api.groupMembers(g.id),
            builder: (c, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: LoclColors.pink));
              final people = [...snap.data!]..sort((a, b) => (store.following.contains(b.id) ? 1 : 0) - (store.following.contains(a.id) ? 1 : 0));
              return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
                Text('${people.length} Mitglieder', style: LoclType.heading),
                const SizedBox(height: 8),
                for (final p in people)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: personAvatarOf(p, size: 42),
                    title: Text(p.name, style: LoclType.textStrong),
                    subtitle: Text(
                        p.id == store.userId
                            ? 'Du'
                            : [
                                if (store.following.contains(p.id)) 'Du folgst',
                                if (p.interests.any(store.interests.contains))
                                  '${p.interests.where(store.interests.contains).length} Gemeinsamkeiten: ${p.interests.where(store.interests.contains).take(2).join(', ')}',
                              ].join(' · ').ifEmpty('Profil ansehen'),
                        style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: p.id == store.userId
                        ? null
                        : IconButton(
                            tooltip: 'Nachricht',
                            icon: const Icon(Icons.chat_bubble_outline_rounded),
                            onPressed: () {
                              Navigator.pop(c);
                              LoclRoutes.dm(context, p);
                            },
                          ),
                    onTap: () {
                      Navigator.pop(c);
                      LoclRoutes.person(context, p);
                    },
                  ),
              ]);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final me = store.me?.id;
    final title = widget.partner?.name ?? widget.group!.name;
    final isGroup = widget.group != null;
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: AppBar(
        leadingWidth: 64,
        leading: const Padding(
            padding: EdgeInsets.only(left: 12),
            child: Center(child: BackButtonRound())),
        backgroundColor: LoclColors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: LoclColors.ink,
        titleSpacing: 0,
        actions: [
          if (isGroup)
            IconButton(
              tooltip: 'Mitglieder',
              icon: const Icon(Icons.people_alt_outlined),
              onPressed: () => _showMembers(widget.group!),
            ),
          PopupMenuButton<String>(
            tooltip: 'Mehr',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: _menu,
            itemBuilder: (_) => [
              loclMenuItem('report', Icons.flag_outlined, isGroup ? 'Gruppe melden' : 'Melden', destructive: true),
              if (!isGroup) loclMenuItem('block', Icons.block_rounded, '${widget.partner!.firstName} blockieren', destructive: true),
            ],
          ),
          const SizedBox(width: 6),
        ],
        title: GestureDetector(
          onTap: widget.partner != null
              ? () => LoclRoutes.person(context, widget.partner!)
              : null,
          child: Row(children: [
            if (widget.partner != null) ...[
              personAvatarOf(widget.partner!, size: 34),
              const SizedBox(width: 10)
            ],
            Flexible(
                child: Text(title,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.heading.copyWith(fontSize: 18))),
          ]),
        ),
      ),
      body: Column(children: [
        if (!_loading && _isRequest) _requestBanner(),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: LoclColors.pink))
              : _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                            isGroup
                                ? 'Noch keine Nachrichten. Sag hallo!'
                                : 'Schreib die erste Nachricht.',
                            textAlign: TextAlign.center,
                            style:
                                LoclType.text.copyWith(color: LoclColors.grey)),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) {
                        final m = _messages[i];
                        final mine = m.sender.id == me;
                        final showName = isGroup &&
                            !mine &&
                            (i == 0 ||
                                _messages[i - 1].sender.id != m.sender.id);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            mainAxisAlignment: mine
                                ? MainAxisAlignment.end
                                : MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (isGroup && !mine) ...[
                                GestureDetector(
                                    onTap: () =>
                                        LoclRoutes.person(context, m.sender),
                                    child: personAvatarOf(m.sender, size: 28)),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: GestureDetector(
                                  onLongPressStart: (d) {
                                    HapticFeedback.mediumImpact();
                                    _react(m, at: d.globalPosition);
                                  },
                                  onDoubleTap: () => _react(m, quick: _quick.first),
                                  child: Column(
                                      crossAxisAlignment: mine
                                          ? CrossAxisAlignment.end
                                          : CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          constraints: BoxConstraints(
                                              maxWidth:
                                                  MediaQuery.sizeOf(context)
                                                          .width *
                                                      0.74),
                                          padding: const EdgeInsets.fromLTRB(
                                              12, 8, 12, 8),
                                          decoration: BoxDecoration(
                                            color: mine
                                                ? LoclColors.pink
                                                : LoclColors.cream,
                                            borderRadius:
                                                BorderRadius.circular(18),
                                          ),
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                if (showName)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 2),
                                                    child: Text(
                                                        m.sender.firstName,
                                                        style: LoclType.meta
                                                            .copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color:
                                                                    LoclColors
                                                                        .pink)),
                                                  ),
                                                if (m.imageUrl != null)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 4),
                                                    child: ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                      child: Image.network(
                                                          m.imageUrl!,
                                                          width: 220,
                                                          fit: BoxFit.cover,
                                                          errorBuilder: (_, __,
                                                                  ___) =>
                                                              const SizedBox(
                                                                  width: 220,
                                                                  height: 120)),
                                                    ),
                                                  )
                                                else if (parseInvite(m.body).$2 != null)
                                                  InviteBubble(body: m.body, mine: mine, sender: m.sender)
                                                else
                                                  Text(m.body,
                                                      style: LoclType.text
                                                          .copyWith(
                                                              color: mine
                                                                  ? LoclColors
                                                                      .pureWhite
                                                                  : LoclColors
                                                                      .ink,
                                                              fontSize: 15)),
                                                const SizedBox(height: 2),
                                                Text(_time(m.createdAt),
                                                    style: LoclType.meta
                                                        .copyWith(
                                                            fontSize: 11,
                                                            color: mine
                                                                ? LoclColors
                                                                    .pureWhite
                                                                    .withValues(
                                                                        alpha:
                                                                            0.75)
                                                                : LoclColors
                                                                    .grey)),
                                              ]),
                                        ),
                                        if (m.reactions.isNotEmpty)
                                          Transform.translate(
                                            offset: const Offset(0, -6),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: LoclColors.pureWhite,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                    color: LoclColors.line),
                                                boxShadow: [
                                                  BoxShadow(
                                                      color: Colors.black
                                                          .withValues(
                                                              alpha: 0.06),
                                                      blurRadius: 6,
                                                      offset:
                                                          const Offset(0, 2))
                                                ],
                                              ),
                                              child: Text(
                                                [
                                                  for (final e
                                                      in m.reactions.entries)
                                                    e.value > 1
                                                        ? '${e.key} ${e.value}'
                                                        : e.key
                                                ].join(' '),
                                                style: const TextStyle(
                                                    fontSize: 13),
                                              ),
                                            ),
                                          ),
                                      ]),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
        SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_emojis)
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                    for (final e in _bar)
                      GestureDetector(
                        onTap: () {
                          final t = _text.text;
                          final sel = _text.selection;
                          final at = sel.isValid ? sel.start : t.length;
                          _text.value = TextEditingValue(
                            text: t.replaceRange(
                                at, sel.isValid ? sel.end : t.length, e),
                            selection:
                                TextSelection.collapsed(offset: at + e.length),
                          );
                        },
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 8),
                            child:
                                Text(e, style: const TextStyle(fontSize: 26))),
                      ),
                  ],
                ),
              ),
            // Eingabeleiste wie bei WhatsApp/iMessage: eine durchgehende Pille,
            // Emoji links und Kamera rechts im Feld; Senden erscheint erst mit Text.
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _text,
              builder: (context, v, _) {
                final hasText = v.text.trim().isNotEmpty;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 46),
                        decoration: BoxDecoration(
                          color: LoclColors.ink.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: LoclColors.ink.withValues(alpha: 0.08)),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          IconButton(
                            tooltip: 'Emojis',
                            onPressed: () => setState(() => _emojis = !_emojis),
                            icon: Icon(_emojis ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined, color: LoclColors.grey),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: TextField(
                                controller: _text,
                                inputFormatters: [LengthLimitingTextInputFormatter(1000)],
                                minLines: 1,
                                maxLines: 6,
                                maxLength: 1000,
                                keyboardType: TextInputType.multiline,
                                textInputAction: TextInputAction.newline,
                                textCapitalization: TextCapitalization.sentences,
                                style: LoclType.text.copyWith(fontSize: 16, height: 1.3),
                                decoration: InputDecoration.collapsed(
                                  hintText: 'Nachricht',
                                  hintStyle: LoclType.text.copyWith(fontSize: 16, color: LoclColors.grey),
                                ),
                                // Zähler erst ab 800 Zeichen, damit die Leiste ruhig bleibt.
                                buildCounter: (context, {required currentLength, required isFocused, maxLength}) => currentLength < 800
                                    ? null
                                    : Text('$currentLength/$maxLength', style: LoclType.meta.copyWith(fontSize: 11)),
                              ),
                            ),
                          ),
                          if (!hasText)
                            IconButton(
                              tooltip: 'Foto senden',
                              onPressed: _sending ? null : _sendPhoto,
                              icon: Icon(Icons.photo_camera_outlined, color: LoclColors.grey),
                            )
                          else
                            const SizedBox(width: 14),
                        ]),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 160),
                      child: hasText
                          ? Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: RoundIconButton(
                                icon: Icons.arrow_upward_rounded,
                                label: 'Senden',
                                background: LoclColors.pink,
                                foreground: LoclColors.pureWhite,
                                onPressed: _sending ? null : _send,
                              ),
                            )
                          : const SizedBox(),
                    ),
                  ]),
                );
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Übersicht aller Direktnachrichten.
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key, this.embedded = false});

  /// Im Community-Tab: ohne eigene Kopfzeile, mit Platz für die Tab-Leiste.
  final bool embedded;
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Conversation> _all = [];
  List<LoclPerson> _friends = [];
  bool _loading = true;
  bool _requests = false;

  bool _isRequest(Conversation c) => !c.iSent && !context.store.isFollowing(c.partner.id);
  List<Conversation> get _items => [for (final c in _all) if (_isRequest(c) == _requests) c];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final api = context.store.api;
      final list = await api.inbox();
      final friends = await api.followingPeople().catchError((_) => <LoclPerson>[]);
      if (mounted)
        setState(() {
          _all = list;
          _friends = friends;
          _loading = false;
        });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _requestToggle() => TextButton(
        onPressed: () => setState(() => _requests = !_requests),
        child: Text(_requests ? 'Chats' : 'Anfragen (${_all.where(_isRequest).length})',
            style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
      );

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      final store = context.store;
      if (!store.signedIn) {
        return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, tabBarSpace(context)), children: [
          EmptyCard(
            icon: Icons.forum_outlined,
            title: 'Deine Chats',
            text: 'Melde dich an, um Nachrichten mit Freunden zu schreiben.',
            action: 'Anmelden',
            onAction: () async {
              if (await ensureSignedIn(context, reason: 'Melde dich an, um Nachrichten zu sehen.')) _load();
            },
          ),
        ]);
      }
      return Column(children: [
        if (_requests || _all.any(_isRequest))
          Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(right: 8), child: _requestToggle())),
        Expanded(child: _body(bottom: tabBarSpace(context))),
      ]);
    }
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar(_requests ? 'Anfragen' : 'Nachrichten', actions: [
        if (_requests || _all.any(_isRequest)) _requestToggle(),
      ]),
      body: Column(children: [
        if (!_requests) _friendsRow(),
        Expanded(child: _body()),
      ]),
    );
  }

  /// Freunde oben im Postfach: wer gerade unterwegs ist (Moment in den
  /// letzten 2 Stunden) zuerst, mit Ort. Gruppen-Chats bleiben in den Gruppen.
  Widget _friendsRow() {
    final store = context.store;
    final now = store.now;
    final recent = <String, LoclMoment>{};
    for (final m in store.moments) {
      if (now.difference(m.createdAt).inMinutes >= 120) continue;
      final cur = recent[m.author.id];
      if (cur == null || m.createdAt.isAfter(cur.createdAt)) recent[m.author.id] = m;
    }
    final people = [..._friends]..sort((a, b) => (recent.containsKey(b.id) ? 1 : 0) - (recent.containsKey(a.id) ? 1 : 0));
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 0, 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: LoclColors.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: LoclSectionLabel('Freunde')),
          TextButton(
            onPressed: () => LoclRoutes.friends(context),
            child: Text(people.isEmpty ? 'Freunde finden' : 'Alle', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
          ),
          const SizedBox(width: 8),
        ]),
        SizedBox(
          height: 104,
          child: people.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(right: 16, top: 8),
                  child: Text('Folge Leuten, dann siehst du hier, wer gerade unterwegs ist.', style: LoclType.meta.copyWith(fontSize: 14)),
                )
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: people.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final p = people[i];
                    final m = recent[p.id];
                    final at = m == null ? null : store.spot(m.spotId);
                    return Pressable(
                      onTap: () => LoclRoutes.dm(context, p),
                      child: SizedBox(
                        width: 70,
                        child: Column(children: [
                          Stack(clipBehavior: Clip.none, children: [
                            personAvatarOf(p, size: 56, ring: m != null),
                            if (m != null)
                              Positioned(
                                right: 0, bottom: 0,
                                child: Container(
                                  width: 16, height: 16,
                                  decoration: BoxDecoration(color: const Color(0xFF3FB993), shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2.5)),
                                ),
                              ),
                          ]),
                          const SizedBox(height: 4),
                          Text(p.firstName, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
                          Text(at?.hasName == true ? at!.name : (m != null ? 'unterwegs' : ''), maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: LoclType.meta.copyWith(fontSize: 10, color: LoclColors.pink, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }

  Widget _body({double bottom = 0}) {
    return _loading
          ? const Center(
              child: CircularProgressIndicator(color: LoclColors.pink))
          : RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(padding: EdgeInsets.only(bottom: bottom), children: [
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                            _requests
                                ? 'Keine offenen Anfragen. Nachrichten von Leuten, denen du nicht folgst, landen hier.'
                                : 'Noch keine Nachrichten. Öffne ein Profil und tipp auf „Nachricht“.',
                            textAlign: TextAlign.center,
                            style:
                                LoclType.text.copyWith(color: LoclColors.grey)),
                      ),
                    ])
                  : ListView.separated(
                      padding: EdgeInsets.only(bottom: bottom),
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => Divider(
                          height: 1, color: LoclColors.line, indent: 72),
                      itemBuilder: (_, i) {
                        final c = _items[i];
                        return ListTile(
                          leading: personAvatarOf(c.partner, size: 46),
                          title: Text(c.partner.name,
                              style: LoclType.textStrong,
                              overflow: TextOverflow.ellipsis),
                          subtitle: Text(plainMessage(c.last.body),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: LoclType.meta.copyWith(
                                  color: c.unread > 0
                                      ? LoclColors.ink
                                      : LoclColors.grey,
                                  fontWeight: c.unread > 0
                                      ? FontWeight.w800
                                      : FontWeight.w500)),
                          trailing: c.unread > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                      color: LoclColors.pink,
                                      borderRadius: BorderRadius.circular(999)),
                                  child: Text('${c.unread}',
                                      style: LoclType.meta.copyWith(
                                          color: LoclColors.pureWhite,
                                          fontWeight: FontWeight.w800)),
                                )
                              : null,
                          onTap: () async {
                            await LoclRoutes.dm(context, c.partner);
                            _load();
                          },
                        );
                      },
                    ),
            );
  }
}


extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
