import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:image_picker/image_picker.dart';
import '../../design/locl_design.dart';
import '../data/locl_api.dart' show TypingRoom, chatPage, chatOlderPage, inboxPage;
import '../data/locl_store.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/chat_backdrop.dart';
import '../widgets/chat_share.dart';
import '../widgets/invite.dart';
import '../widgets/home_parts.dart' show GroupPhoto;
import '../widgets/activity_list.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/auth_gate.dart';
import '../widgets/people_parts.dart' show PeopleSuggestionTile;
import '../widgets/report_sheet.dart';
import '../widgets/meetup_card.dart' show activitySurface, activityIcon, meetupText, meetupWhen;
import 'meetup_chat_screen.dart';
import 'shell_screen.dart';

/// Chat-Verlauf für eine Gruppe oder eine Direktnachricht.
/// Lädt alle paar Sekunden neu, solange der Chat offen ist.
class ChatScreen extends StatefulWidget {
  const ChatScreen.dm({super.key, required LoclPerson this.partner})
      : group = null,
        meetup = null;
  const ChatScreen.group({super.key, required LoclGroup this.group})
      : partner = null,
        meetup = null;
  /// Belal 14.12.: Aktivitäts-Chat sieht aus und funktioniert wie jeder Chat.
  const ChatScreen.meetup({super.key, required LoclMeetup this.meetup})
      : partner = null,
        group = null;
  final LoclPerson? partner;
  final LoclGroup? group;
  final LoclMeetup? meetup;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<ChatMessage> _messages = [];
  bool _loading = true;

  /// Erster Abruf seit dem Öffnen (auch wenn schon Nachrichten aus dem
  /// Zwischenspeicher stehen).
  bool _first = true;
  bool _sending = false;

  /// Belal 16.12. nachts (Video 23:30): Jeder Chat öffnete mit grauen
  /// Platzhalter-Blasen, die dann in die Nachrichten überblendeten. Jetzt
  /// steht beim erneuten Öffnen sofort der letzte Stand da, der Abruf
  /// ergänzt nur Neues.
  static final Map<String, List<ChatMessage>> _cache = {};
  String get _cacheKey => widget.partner != null
      ? 'p${widget.partner!.id}'
      : widget.meetup != null
          ? 'm${widget.meetup!.id}'
          : 'g${widget.group!.id}';
  static const _quick = ['❤️', '😂', '👍', '😮', '🔥', '🙏'];
  ChatMessage? _replying;
  ChatMessage? _editing;
  TypingRoom? _room;
  StreamSubscription<Set<String>>? _typingSub;
  Set<String> _typers = {};
  bool _showHint = false;
  final _focus = FocusNode();
  /// Nach "Chat löschen" in der Liste: ältere Nachrichten nur bei mir ausblenden.
  DateTime? _hiddenBefore;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    if (_cache[_cacheKey] case final c? when c.isNotEmpty) {
      _messages = c;
      _loading = false;
      _toEnd();
    }
    _focus.addListener(_stickToEnd);
    // 15.12.: oben angekommen -> ältere Nachrichten nachladen.
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.pixels < 300) _loadOlder();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.partner != null) {
        _hiddenBefore = (await context.store.api.chatPrefs())[widget.partner!.id]?.hiddenBefore;
        if (!mounted) return;
      }
      _load();
      // Höchstens 8 s Platzhalter, dann ehrlich sagen, dass das Netz fehlt.
      Future.delayed(const Duration(seconds: 8), () {
        if (mounted && _loading) setState(() {
          _loading = false;
          _failed = true;
        });
      });
      _joinTyping();
      SharedPreferences.getInstance().then((p) {
        if (mounted && p.getBool('chat.hint') != true) setState(() => _showHint = true);
      });
    });
    // Nur nachfragen, wenn der Chat zu sehen ist und die App offen ist.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || isCovered(context) || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      _load();
    });
    _text.addListener(() {
      if (_text.text.trim().isNotEmpty && _editing == null) _room?.ping();
    });
  }

  /// "schreibt gerade…" über einen flüchtigen Realtime-Kanal (ohne Datenbank).
  void _joinTyping() {
    final store = context.store;
    final me = store.userId;
    if (me == null) return;
    final room = widget.partner != null
        ? 'dm:${([me, widget.partner!.id]..sort()).join(':')}'
        : widget.meetup != null
            ? 'meetup:${widget.meetup!.id}'
            : 'group:${widget.group!.id}';
    _room = store.api.typingRoom(room);
    _typingSub = _room!.typing.listen((names) {
      if (mounted) setState(() => _typers = names);
    });
  }

  Future<void> _hideHint() async {
    if (!_showHint) return;
    setState(() => _showHint = false);
    (await SharedPreferences.getInstance()).setBool('chat.hint', true);
  }

  LoclStore? _badgeStore;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _badgeStore ??= context.store;
  }

  @override
  void dispose() {
    // Gelesen-Stand ist gesetzt: Zahl am Icon/Postfach neu holen.
    final st = _badgeStore;
    if (st != null) Future.delayed(const Duration(milliseconds: 400), st.loadBadge);
    _poll?.cancel();
    _typingSub?.cancel();
    _room?.dispose();
    _focus.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Senior-Check 14.12.: Ohne Netz stapelten sich die 5-s-Abrufe (49
  /// Anfragen in 12 s) und das Skelett blieb ewig stehen.
  bool _busy = false;
  bool _failed = false;

  Future<void> _load({bool force = false}) async {
    if (_busy) return;
    _busy = true;
    final api = context.store.api;
    try {
      final h = _hiddenBefore;
      final raw = await _fetch();
      final latest = [for (final m in raw) if (h == null || m.createdAt.isAfter(h)) m];
      // Schon nachgeladene ältere Nachrichten bleiben vor den neuesten stehen.
      final list = [
        for (final o in _older) if (latest.isEmpty || o.createdAt.isBefore(latest.first.createdAt)) o,
        ...latest,
      ];
      if (!mounted) return;
      if (_first) _olderMore = raw.length >= chatPage && latest.length == raw.length;
      final grew = list.length != _messages.length || (list.isNotEmpty && list.last.id != _messages.last.id);
      // Gelesen nur melden, wenn es etwas Neues gibt (nicht alle 5 s).
      if (_first || grew) {
        if (widget.partner != null) unawaited(api.markRead(widget.partner!.id).catchError((_) {}));
        if (widget.meetup != null) unawaited(api.markMeetupRead(widget.meetup!.id).catchError((_) {}));
      }
      _first = false;
      _cache[_cacheKey] = latest;
      setState(() {
        _messages = list;
        _loading = false;
        _failed = false;
      });
      if (force) return;
      if (grew) _toEnd();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = _messages.isEmpty;
        });
      }
    } finally {
      _busy = false;
    }
  }

  Future<List<ChatMessage>> _fetch({DateTime? before}) {
    final api = context.store.api;
    if (widget.partner != null) return api.conversation(widget.partner!.id, before: before);
    if (widget.meetup != null) return api.meetupMessages(widget.meetup!.id, before: before);
    return api.groupMessages(widget.group!.id, before: before);
  }

  /// Ältere Nachrichten (seitenweise, je [chatOlderPage]); die Position im
  /// Verlauf bleibt dabei stehen.
  List<ChatMessage> _older = [];
  bool _olderMore = false;
  bool _olderBusy = false;

  Future<void> _loadOlder() async {
    if (!_olderMore || _olderBusy || _loading || _messages.isEmpty) return;
    _olderBusy = true;
    setState(() {});
    try {
      final h = _hiddenBefore;
      final raw = await _fetch(before: _messages.first.createdAt);
      if (!mounted) return;
      final page = [for (final m in raw) if (h == null || m.createdAt.isAfter(h)) m];
      final have = {for (final m in _messages) m.id};
      final add = [for (final m in page) if (!have.contains(m.id)) m];
      final oldMax = _scroll.hasClients ? _scroll.position.maxScrollExtent : 0.0;
      setState(() {
        _older = [...add, ..._older];
        _messages = [...add, ..._messages];
        _olderMore = raw.length >= chatOlderPage && page.length == raw.length;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final grow = _scroll.position.maxScrollExtent - oldMax;
        if (grow > 0) _scroll.jumpTo(_scroll.position.pixels + grow);
      });
    } catch (_) {
      // Netz weg: beim nächsten Hochscrollen nochmal.
    } finally {
      _olderBusy = false;
      if (mounted) setState(() {});
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients)
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    HapticFeedback.lightImpact();
    setState(() => _sending = true);
    final api = context.store.api;
    final editing = _editing, replying = _replying;
    try {
      if (editing != null) {
        await api.editMessage(editing.id, _kind, body);
      } else {
        await _sendBody(body, replyTo: replying?.id);
      }
      _text.clear();
      if (mounted) setState(() { _editing = null; _replying = null; });
      await _load(force: editing != null);
    } catch (_) {
      if (!mounted) return;
      final me = context.store.userId;
      final waiting = widget.partner != null &&
          _messages.any((m) => m.sender.id == me) &&
          !_messages.any((m) => m.sender.id != me);
      if (editing != null) {
        showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
        return;
      }
      showLoclSnack(
          context,
          waiting
              ? 'Du kannst weiterschreiben, sobald ${widget.partner!.firstName} antwortet oder dir folgt.'
              : 'Senden hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String get _kind => widget.partner != null ? 'dm' : widget.meetup != null ? 'meetup' : 'group';

  /// Fotos, Antworten, Reaktionen: im Aktivitäts-Chat erst mit Migration meetup_chat_v2.
  bool get _extras => widget.meetup == null || context.store.api.meetupChatV2;

  Future<void> _sendBody(String body, {String? replyTo}) {
    final api = context.store.api;
    if (widget.partner != null) return api.sendDm(widget.partner!.id, body, replyTo: replyTo);
    if (widget.meetup != null) return api.sendMeetupMessage(widget.meetup!.id, body, replyTo: replyTo);
    return api.sendGroupMessage(widget.group!.id, body, replyTo: replyTo);
  }

  /// Langes Drücken wie in Chat-Apps: oben Emoji-Leiste (nur bei fremden
  /// Nachrichten), darunter ein Glas-Menü mit den üblichen Aktionen.
  Future<void> _actions(ChatMessage m, {Offset? at, String? quick}) async {
    _hideHint();
    final mine = m.sender.id == context.store.userId;
    final api = context.store.api;
    final isText = m.imageUrl == null && parseInvite(m.body).$2 == null && parseItem(m.body) == null;
    final canEdit = mine && isText && (widget.meetup != null ? api.meetupChatV2 : api.chatEditing) && context.store.now.difference(m.createdAt).inMinutes < 15;
    if (quick != null && (mine || !_extras)) return;
    final pick = quick ?? await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Schließen',
      barrierColor: const Color(0x55111111),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, __) {
        final size = MediaQuery.sizeOf(ctx);
        final y = (at?.dy ?? size.height / 2).clamp(140.0, size.height - 260.0);
        final align = mine ? Alignment.centerRight : Alignment.centerLeft;
        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6), child: const SizedBox.expand()),
            ),
          ),
          if (!mine && _extras)
            Positioned(
              top: y - 72, left: 16, right: 16,
              child: Align(
                alignment: align,
                child: LoclGlass(
                  radius: 999,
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
                              color: m.myReaction == e ? LoclColors.ink.withValues(alpha: 0.08) : Colors.transparent,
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
          Positioned(
            top: y + 8, left: 16, right: 16,
            child: Align(
              alignment: align,
              child: SizedBox(
                width: 230,
                child: ContextMenuList<String>(
                  onPick: (v) => Navigator.pop(ctx, v),
                  items: [
                    if (!mine && _extras) const GlassMenuItem('__reply', Icons.reply_rounded, 'Antworten'),
                    if (isText || parseInvite(m.body).$1.isNotEmpty) const GlassMenuItem('__copy', Icons.copy_rounded, 'Kopieren'),
                    if (canEdit) const GlassMenuItem('__edit', Icons.edit_outlined, 'Bearbeiten'),
                    if (mine) const GlassMenuItem('__delete', Icons.delete_outline_rounded, 'Löschen', destructive: true),
                  ],
                ),
              ),
            ),
          ),
        ]);
      },
      transitionBuilder: (_, a, __, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: child),
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case '__copy':
        await Clipboard.setData(ClipboardData(text: parseInvite(m.body).$1));
        HapticFeedback.selectionClick();
        return;
      case '__reply':
        setState(() { _replying = m; _editing = null; });
        _focus.requestFocus();
        return;
      case '__edit':
        setState(() { _editing = m; _replying = null; });
        _text.value = TextEditingValue(text: m.body, selection: TextSelection.collapsed(offset: m.body.length));
        _focus.requestFocus();
        return;
      case '__delete':
        return _delete(m);
    }
    try {
      await api.reactMessage(m.id, _kind, pick == m.myReaction ? null : pick);
      await _load(force: true);
    } catch (_) {
      if (mounted)
        showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  Future<void> _delete(ChatMessage m) async {
    final ok = await showGlassConfirm(context, title: 'Nachricht löschen?', text: 'Sie wird für alle im Chat gelöscht.', action: 'Löschen');
    if (ok != true || !mounted) return;
    final before = _messages;
    setState(() => _messages = [for (final x in _messages) if (x.id != m.id) x]);
    try {
      await context.store.api.deleteMessage(m.id, _kind);
    } catch (_) {
      if (!mounted) return;
      setState(() => _messages = before);
      showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }



  /// "+" im Eingabefeld: Kamera, Mediathek, Spot teilen, Aktivität vorschlagen.
  Future<void> _plus(BuildContext anchor) async {
    // Belal 16.12. nachts (Video 23:30): Mit offener Tastatur sprang die
    // Eingabezeile, das Menü erschien an der alten Stelle, und nach dem
    // Schließen kam die Tastatur ruckartig zurück (das Menü merkte sich das
    // Textfeld als Fokus). Jetzt erst die Tastatur in Ruhe einfahren lassen,
    // dann das Menü an der richtigen Stelle öffnen.
    final view = View.of(context);
    final hadKeyboard = view.viewInsets.bottom > 0;
    FocusManager.instance.primaryFocus?.unfocus();
    if (hadKeyboard) {
      for (var i = 0; i < 30 && mounted && view.viewInsets.bottom > 0; i++) {
        await Future.delayed(const Duration(milliseconds: 20));
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !anchor.mounted) return;
    }
    // Belal 14.12.: alle Menüs im gleichen iOS-Kontextmenü-Stil.
    final pick = await showGlassMenu<String>(anchor, [
      if (_extras) ...const [
        GlassMenuItem('camera', DaleIcons.camera, 'Kamera'),
        GlassMenuItem('gallery', Icons.photo_library_outlined, 'Mediathek'),
      ],
      const GlassMenuItem('spot', DaleIcons.place, 'Spot oder Event teilen'),
      const GlassMenuItem('invite', Icons.event_available_outlined, 'Aktivität vorschlagen'),
    ], width: 260);
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'camera':
        return _sendPhoto(ImageSource.camera);
      case 'gallery':
        return _sendPhoto(ImageSource.gallery);
      case 'spot':
      case 'invite':
        final body = pick == 'spot' ? await pickSpotOrEvent(context) : await pickActivityForChat(context);
        if (body == null || body.isEmpty || !mounted) return;
        setState(() => _sending = true);
        try {
          await _sendBody(body);
          await _load();
        } catch (_) {
          if (mounted) showLoclSnack(context, 'Senden hat nicht geklappt. Versuch es gleich nochmal.');
        } finally {
          if (mounted) setState(() => _sending = false);
        }
    }
  }


  Future<void> _sendPhoto([ImageSource source = ImageSource.gallery]) async {
    final file = await ImagePicker().pickImage(
        source: source, maxWidth: 1400, imageQuality: 82);
    if (file == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.length > 10 * 1024 * 1024) {
        if (mounted) showLoclSnack(context, 'Das Foto ist zu groß (höchstens 10 MB).');
        return;
      }
      final mime =
          file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      await context.store.api.sendChatImage(
          groupId: widget.group?.id,
          partnerId: widget.partner?.id,
          meetupId: widget.meetup?.id,
          bytes: bytes,
          mime: mime);
      await _load(force: true);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Senden hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _menu(String choice) async {
    if (choice == 'report') {
      if (widget.meetup != null) return reportContent(context, type: 'meetup', id: widget.meetup!.id, what: 'Aktivität');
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
          // 15.12.: seitenweise (je 50), Rest beim Scrollen; Zahl aus der Gruppe.
          child: _PagedMembers(
            load: (offset) => store.api.groupMembers(g.id, offset: offset),
            builder: (c, people, more) {
              people = [...people]..sort((a, b) => (store.following.contains(b.id) ? 1 : 0) - (store.following.contains(a.id) ? 1 : 0));
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                itemCount: people.length + 1,
                itemBuilder: (_, j) {
                if (j == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(membersText(g.memberCount > people.length ? g.memberCount : people.length), style: LoclType.heading),
                  );
                }
                final p = people[j - 1];
                if (j >= people.length - 5) more();
                return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: personAvatarOf(p, size: 42),
                    title: Text(p.name, style: LoclType.textStrong),
                    subtitle: Text(
                        p.id == store.userId
                            ? 'Du'
                            : [
                                if (store.following.contains(p.id)) 'Folgst du',
                                if (p.interests.any(store.interests.contains))
                                  '${p.interests.where(store.interests.contains).length} Gemeinsamkeiten: ${p.interests.where(store.interests.contains).take(2).join(', ')}',
                              ].join(' · ').ifEmpty('Profil ansehen'),
                        style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: p.id == store.userId
                        ? null
                        : IconButton(
                            tooltip: 'Nachricht',
                            icon: const DaleIcon(DaleIcons.chat),
                            onPressed: () {
                              Navigator.pop(c);
                              LoclRoutes.dm(context, p);
                            },
                          ),
                    onTap: () {
                      Navigator.pop(c);
                      LoclRoutes.person(context, p);
                    },
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  /// Belal 14.12.: Tippt man ins Feld, steht der Verlauf ganz unten bei der
  /// letzten Nachricht, auch während die Tastatur aufgeht (wie WhatsApp).
  double _lastInset = 0;
  void _stickToEnd() {
    if (_focus.hasFocus) _toEnd();
  }

  @override
  Widget build(BuildContext context) {
    // Tastatur geht auf (Einrückung wächst): bei jedem Schritt mit nach unten.
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (inset > _lastInset) _stickToEnd();
    _lastInset = inset;
    final store = context.store;
    final me = store.me?.id;
    final mt = widget.meetup == null
        ? null
        : [...store.meetups, ...store.allMeetups, ...store.gesuche].where((x) => x.id == widget.meetup!.id).firstOrNull ?? widget.meetup!;
    // Aktivitäts-Chat heißt wie die Aktivität, nicht nur nach der Kategorie ("Kaffee").
    final title = widget.partner?.name ?? widget.group?.name ?? (mt == null ? 'Aktivität' : meetupText(context, mt));
    final isGroup = widget.partner == null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureComposer());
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
          if (widget.group != null)
            IconButton(
              tooltip: 'Mitglieder',
              icon: const DaleIcon(DaleIcons.friends),
              onPressed: () => _showMembers(widget.group!),
            ),
          Builder(
            builder: (b) => IconButton(
              tooltip: 'Mehr',
              icon: const Icon(Icons.more_horiz_rounded),
              onPressed: () async {
                final c = await showGlassMenu<String>(b, [
                  GlassMenuItem('report', Icons.flag_outlined, mt != null ? 'Aktivität melden' : (isGroup ? 'Gruppe melden' : 'Melden'), destructive: true),
                  if (!isGroup) GlassMenuItem('block', Icons.block_rounded, '${widget.partner!.firstName} blockieren', destructive: true),
                ]);
                if (c != null) _menu(c);
              },
            ),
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
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.pageTitle),
                AnimatedSize(
                  duration: const Duration(milliseconds: 150),
                  child: _typers.isEmpty
                      ? const SizedBox(height: 0)
                      : Text(
                          isGroup ? '${_typers.take(2).join(', ')} schreibt gerade…' : 'schreibt gerade…',
                          overflow: TextOverflow.ellipsis,
                          style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.pink)),
                ),
              ]),
            ),
          ]),
        ),
      ),
      body: Column(children: [
        // Aktivitäts-Chat: oben die Aktivität und die Mitglieder (Belal 14.12.).
        if (mt != null) ...[
          MeetupChatHead(meetup: mt, onMembers: () => showChatMembers(context, mt)),
          const Divider(height: 1),
        ],
        if (!_loading && _isRequest) _requestBanner(),
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child:
          // Build 72: Blasen-Platzhalter statt Lade-Kreisel, weich überblenden.
          ChatBackdrop(child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _loading
              ? const _ChatSkeleton(key: ValueKey('l'))
              : KeyedSubtree(key: const ValueKey('c'), child: _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: EmptyLine(
                            _failed
                                ? 'Keine Verbindung. Wir versuchen es gleich nochmal.'
                                : widget.partner == null ? 'Noch keine Nachrichten, sag kurz Hallo.' : 'Noch keine Nachrichten',
                            icon: DaleIcons.chat, center: true),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      // Platz unter der schwebenden Eingabe (Liquid Glass, Belal 18.12.).
                      padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + _composerH),
                      itemCount: _messages.length + (_showHint ? 1 : 0),
                      itemBuilder: (_, j) {
                        if (_showHint && j == 0) return _hint();
                        final i = _showHint ? j - 1 : j;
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
                                child: Dismissible(
                                  // Nach rechts wischen = antworten (wie bei WhatsApp).
                                  key: ValueKey('swipe-${m.id}'),
                                  direction: mine || !_extras ? DismissDirection.none : DismissDirection.startToEnd,
                                  dismissThresholds: const {DismissDirection.startToEnd: 0.2},
                                  confirmDismiss: (_) async {
                                    HapticFeedback.selectionClick();
                                    setState(() { _replying = m; _editing = null; });
                                    _focus.requestFocus();
                                    return false;
                                  },
                                  background: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: Icon(Icons.reply_rounded, color: LoclColors.grey),
                                    ),
                                  ),
                                  child: GestureDetector(
                                  onLongPressStart: (d) {
                                    HapticFeedback.mediumImpact();
                                    _actions(m, at: d.globalPosition);
                                  },
                                  onDoubleTap: () => _actions(m, quick: _quick.first),
                                  child: Column(
                                      crossAxisAlignment: mine
                                          ? CrossAxisAlignment.end
                                          : CrossAxisAlignment.start,
                                      children: [
                                        // Belal 14.12.: Bilder ohne Blase, wie bei WhatsApp.
                                        if (m.imageUrl != null && m.replyTo == null)
                                          BareChatImage(
                                              url: m.imageUrl!,
                                              time: _time(m.createdAt),
                                              name: showName ? m.sender.firstName : null)
                                        else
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
                                                ? LoclColors.myBubble
                                                : ChatBackdrop.otherBubble,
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
                                                if (m.replyTo != null)
                                                  _quote(m.replyTo!, mine),
                                                if (m.imageUrl != null)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 4),
                                                    child: ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                      child: NetImage(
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
                                                else if (parseItem(m.body) != null)
                                                  ItemBubble(body: m.body)
                                                else if (parseInvite(m.body).$2 != null)
                                                  InviteBubble(body: m.body, mine: mine, sender: m.sender)
                                                else
                                                  Text(m.body,
                                                      style: LoclType.text
                                                          .copyWith(
                                                              color: LoclColors.ink,
                                                              fontSize: 15)),
                                                const SizedBox(height: 2),
                                                Text(m.editedAt != null ? 'Bearbeitet ${_time(m.createdAt)}' : _time(m.createdAt),
                                                    style: LoclType.meta
                                                        .copyWith(
                                                            fontSize: 11,
                                                            color: LoclColors.grey)),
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
                                                color: LoclColors.card,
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
                              ),
                              if (!mine)
                                // Sichtbarer Hinweis: hier kann ich reagieren.
                                Padding(
                                  padding: const EdgeInsets.only(left: 2, bottom: 10),
                                  child: Semantics(
                                    button: true, label: 'Reagieren',
                                    child: InkResponse(
                                      radius: 18,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        _actions(m);
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.all(6),
                                        child: Icon(Icons.add_reaction_outlined, size: 18, color: LoclColors.grey),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    )),
          )),
            ),
            Positioned(left: 0, right: 0, bottom: 0, child: _composer()),
          ]),
        ),
      ]),
    );
  }

  /// Eingabe wie WhatsApp und iMessage seit iOS 26 (Belal 18.12.): schwebt
  /// als Glas über dem Verlauf, die Nachrichten laufen darunter durch. "+"
  /// als eigener Glas-Kreis links (Kamera, Mediathek, Spot, Aktivität), Kamera
  /// rechts im Feld; Senden erscheint erst mit Text.
  Widget _composer() => SafeArea(
        top: false,
        child: Column(
            key: _composerKey,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_replying != null || _editing != null) _composerBar(),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _text,
                builder: (context, v, _) {
                  final hasText = v.text.trim().isNotEmpty;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (_editing == null) ...[
                            Builder(
                              builder: (b) => _glassCircle(
                                child: RoundIconButton(
                                  icon: Icons.add_rounded,
                                  label: 'Anhängen',
                                  size: 46,
                                  background: Colors.transparent,
                                  onPressed: _sending ? null : () => _plus(b),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: _glassShadow),
                              child: LiquidGlass(
                                borderRadius: BorderRadius.circular(24),
                                milk: 0.7,
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 46),
                                  child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 12),
                                            child: TextField(
                                              controller: _text,
                                              focusNode: _focus,
                                              inputFormatters: [
                                                LengthLimitingTextInputFormatter(
                                                    1000)
                                              ],
                                              minLines: 1,
                                              maxLines: 6,
                                              maxLength: 1000,
                                              keyboardType:
                                                  TextInputType.multiline,
                                              textInputAction:
                                                  TextInputAction.newline,
                                              textCapitalization:
                                                  TextCapitalization.sentences,
                                              style: LoclType.text.copyWith(
                                                  fontSize: 16, height: 1.3),
                                              decoration:
                                                  InputDecoration.collapsed(
                                                hintText: 'Nachricht',
                                                hintStyle: LoclType.text
                                                    .copyWith(
                                                        fontSize: 16,
                                                        color: LoclColors.grey),
                                              ),
                                              // Zähler erst ab 800 Zeichen, damit die Leiste ruhig bleibt.
                                              buildCounter: (context,
                                                      {required currentLength,
                                                      required isFocused,
                                                      maxLength}) =>
                                                  currentLength < 800
                                                      ? null
                                                      : Text(
                                                          '$currentLength/$maxLength',
                                                          style: LoclType.meta
                                                              .copyWith(
                                                                  fontSize:
                                                                      11)),
                                            ),
                                          ),
                                        ),
                                        if (!hasText && _editing == null)
                                          IconButton(
                                            tooltip: 'Foto aufnehmen',
                                            onPressed: _sending
                                                ? null
                                                : () => _sendPhoto(
                                                    ImageSource.camera),
                                            icon: DaleIcon(DaleIcons.camera,
                                                color: LoclColors.grey),
                                          )
                                        else
                                          const SizedBox(width: 14),
                                      ]),
                                ),
                              ),
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 160),
                            child: hasText
                                ? Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: RoundIconButton(
                                      icon: _editing != null
                                          ? Icons.check_rounded
                                          : Icons.arrow_upward_rounded,
                                      label: _editing != null
                                          ? 'Speichern'
                                          : 'Senden',
                                      size: 46,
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
      );

  static List<BoxShadow> get _glassShadow => [
        BoxShadow(
            color: const Color(0xFF111111)
                .withValues(alpha: LoclColors.dark ? 0.35 : 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6))
      ];

  Widget _glassCircle({required Widget child}) => DecoratedBox(
        decoration:
            BoxDecoration(shape: BoxShape.circle, boxShadow: _glassShadow),
        child: LiquidGlass(
            borderRadius: BorderRadius.circular(999), milk: 0.7, child: child),
      );

  /// Höhe der schwebenden Eingabe, damit die letzte Nachricht frei bleibt.
  final _composerKey = GlobalKey();
  double _composerH = 70;
  void _measureComposer() {
    final h = (_composerKey.currentContext?.findRenderObject() as RenderBox?)
        ?.size
        .height;
    if (h != null && mounted && (h - _composerH).abs() > 0.5) {
      final atEnd = _scroll.hasClients &&
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 4;
      setState(() => _composerH = h);
      if (atEnd) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients)
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    }
  }

  /// Einmaliger Hinweis, dass langes Drücken Reaktionen und Aktionen öffnet.
  Widget _hint() => Center(
        child: GestureDetector(
          onTap: _hideHint,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.add_reaction_outlined, size: 16, color: LoclColors.grey),
              const SizedBox(width: 6),
              Text('Nachricht gedrückt halten für Reaktionen', style: LoclType.meta.copyWith(fontSize: 12)),
              const SizedBox(width: 6),
              Icon(Icons.close_rounded, size: 14, color: LoclColors.grey),
            ]),
          ),
        ),
      );

  /// Zitat einer Nachricht, auf die geantwortet wird.
  Widget _quote(String id, bool mine) {
    ChatMessage? q;
    for (final x in _messages) {
      if (x.id == id) { q = x; break; }
    }
    final fg = LoclColors.ink;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: BoxDecoration(
        color: LoclColors.ink.withValues(alpha: mine ? 0.06 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: LoclColors.pink, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(q == null ? 'Nachricht' : (q.sender.id == context.store.userId ? 'Du' : q.sender.firstName),
            style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        Text(q == null ? 'Nicht mehr verfügbar' : plainMessage(q.body),
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: LoclType.meta.copyWith(fontSize: 13, color: fg.withValues(alpha: 0.85))),
      ]),
    );
  }

  /// Leiste über dem Eingabefeld: "Antwort an …" oder "Nachricht bearbeiten".
  Widget _composerBar() {
    final editing = _editing != null;
    final m = _editing ?? _replying!;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: const Border(left: BorderSide(color: LoclColors.pink, width: 3)),
      ),
      child: Row(children: [
        Icon(editing ? Icons.edit_outlined : Icons.reply_rounded, size: 18, color: LoclColors.pink),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(editing ? 'Nachricht bearbeiten' : 'Antwort an ${m.sender.id == context.store.userId ? 'dich' : m.sender.firstName}',
                style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.ink)),
            Text(plainMessage(m.body), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 13)),
          ]),
        ),
        IconButton(
          tooltip: 'Abbrechen',
          icon: Icon(Icons.close_rounded, size: 20, color: LoclColors.grey),
          onPressed: () {
            if (editing) _text.clear();
            setState(() { _editing = null; _replying = null; });
          },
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
  bool _loading = true;
  bool _requests = false;

  Map<String, ChatPref> _prefs = {};
  /// Beidseitig connected (oben als runde Reihe).
  List<LoclPerson> _connections = [];
  /// Letzte Nachricht je Aktivitäts-Chat.
  Map<String, ChatMessage> _meetupLast = {};
  /// Belal 19.12.: Gruppen-Chats mit Nachrichten der letzten 6 Std. stehen mit in der Liste.
  Map<String, ChatMessage> _groupLast = {};
  /// Briefkasten: Chats oder Aktivität (Glocke).
  bool _activity = false;

  /// Belal 18.12.: Suchfeld oben (wie WhatsApp/Instagram), filtert Chats
  /// und Connections nach Name und letzter Nachricht.
  final _q = TextEditingController();
  String get _query => _q.text.trim().toLowerCase();
  bool _matchPerson(LoclPerson p) =>
      _query.isEmpty || p.displayName.toLowerCase().contains(_query) || (p.username?.toLowerCase().contains(_query) ?? false);

  bool _isRequest(Conversation c) => !c.iSent && !context.store.isFollowing(c.partner.id);
  bool _hidden(Conversation c) {
    final h = _prefs[c.partner.id]?.hiddenBefore;
    return h != null && !c.last.createdAt.isAfter(h);
  }
  bool _unread(Conversation c) => c.unread > 0 || (_prefs[c.partner.id]?.unread ?? false);
  bool _pinned(Conversation c) => _prefs[c.partner.id]?.pinned ?? false;

  /// Angepinnte Chats oben, sonst nach letzter Nachricht.
  List<Conversation> get _items {
    final list = [for (final c in _all) if (_isRequest(c) == _requests && !_hidden(c)) c];
    list.sort((a, b) {
      final p = (_pinned(b) ? 1 : 0) - (_pinned(a) ? 1 : 0);
      return p != 0 ? p : b.last.createdAt.compareTo(a.last.createdAt);
    });
    return list;
  }

  /// Ändert eine Chat-Einstellung sofort sichtbar und speichert sie.
  Future<void> _setPref(Conversation c, ChatPref next, Future<void> Function() save) async {
    final before = _prefs[c.partner.id];
    setState(() => _prefs = {..._prefs, c.partner.id: next});
    try {
      await save();
    } catch (_) {
      if (!mounted) return;
      setState(() => _prefs = {..._prefs, c.partner.id: before ?? const ChatPref()});
      showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  ChatPref _pref(Conversation c) => _prefs[c.partner.id] ?? const ChatPref();

  Future<void> _toggleRead(Conversation c) async {
    final api = context.store.api;
    final p = _pref(c);
    if (_unread(c)) {
      final next = ChatPref(pinned: p.pinned, mutedUntil: p.mutedUntil, hiddenBefore: p.hiddenBefore);
      await _setPref(c, next, () async {
        await api.markRead(c.partner.id);
        await api.setChatPref(c.partner.id, unread: false);
      });
      _load();
    } else {
      await _setPref(c, ChatPref(pinned: p.pinned, mutedUntil: p.mutedUntil, hiddenBefore: p.hiddenBefore, unread: true),
          () => api.setChatPref(c.partner.id, unread: true));
    }
  }

  Future<void> _togglePin(Conversation c) {
    final p = _pref(c);
    return _setPref(c, ChatPref(pinned: !p.pinned, mutedUntil: p.mutedUntil, hiddenBefore: p.hiddenBefore, unread: p.unread),
        () => context.store.api.setChatPref(c.partner.id, pinned: !p.pinned));
  }

  Future<void> _toggleMute(Conversation c) {
    final p = _pref(c);
    final muted = p.muted(DateTime.now());
    final until = DateTime.now().add(const Duration(days: 3650));
    return _setPref(c, ChatPref(pinned: p.pinned, mutedUntil: muted ? null : until, hiddenBefore: p.hiddenBefore, unread: p.unread),
        () => muted
            ? context.store.api.setChatPref(c.partner.id, unmute: true)
            : context.store.api.setChatPref(c.partner.id, mutedUntil: until));
  }

  Future<void> _hide(Conversation c) async {
    final ok = await showGlassConfirm(context, title: 'Chat mit ${c.partner.firstName} löschen?',
        text: 'Der Verlauf verschwindet nur bei dir. Schreibt ihr euch wieder, taucht der Chat neu auf.', action: 'Löschen');
    if (ok != true || !mounted) return;
    final p = _pref(c);
    final now = DateTime.now();
    await _setPref(c, ChatPref(pinned: false, mutedUntil: p.mutedUntil, hiddenBefore: now),
        () => context.store.api.setChatPref(c.partner.id, hiddenBefore: now, pinned: false, unread: false));
  }

  @override
  void initState() {
    super.initState();
    _q.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      // Für den Abbinder "Für dich heute" bei wenigen Chats.
      if (mounted) unawaited(context.store.loadPeopleToday().then((_) {
        if (mounted) setState(() {});
      }).catchError((_) {}));
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _openDm(LoclPerson p) async {
    await LoclRoutes.dm(context, p);
    await Future.delayed(const Duration(milliseconds: 450));
    if (mounted) _load();
  }

  /// Belal 18.12.: Stift oben rechts = neuen Chat mit einer Connection starten.
  Future<void> _newChat() async {
    final people = [..._connections]..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    final picked = await showGlassSheet<LoclPerson>(context, builder: (c) => _NewChatSheet(people: people));
    if (picked != null && mounted) _openDm(picked);
  }

  Widget _searchField() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: TextField(
          controller: _q,
          inputFormatters: [LengthLimitingTextInputFormatter(40)],
          textInputAction: TextInputAction.search,
          style: LoclType.text,
          decoration: InputDecoration(
            hintText: 'Suchen',
            hintStyle: LoclType.text.copyWith(color: LoclColors.grey),
            prefixIcon: Icon(Icons.search_rounded, color: LoclColors.grey),
            suffixIcon: _q.text.isEmpty
                ? null
                : IconButton(icon: Icon(Icons.cancel_rounded, size: 18, color: LoclColors.grey), onPressed: _q.clear, tooltip: 'Leeren'),
            filled: true,
            fillColor: LoclColors.ink.withValues(alpha: 0.06),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 11),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
      );

  Future<void> _load() async {
    try {
      final api = context.store.api;
      // Parallel statt nacheinander.
      final listF = api.inbox();
      final prefsF = api.chatPrefs();
      final connF = api.friendPeople().catchError((_) => <LoclPerson>[]);
      final lastF = api.lastChatMessages('meetup', [for (final m in _myMeetups()) m.id]).catchError((_) => <String, ChatMessage>{});
      final groupF = api.lastChatMessages('group', [for (final g in context.store.myGroups) g.id]).catchError((_) => <String, ChatMessage>{});
      final list = await listF;
      final prefs = await prefsF;
      final conn = await connF;
      final last = await lastF;
      final groupLast = await groupF;
      if (mounted)
        setState(() {
          _all = list;
          _connections = [for (final p in conn) if (!context.store.hideBot(p)) p];
          _meetupLast = last;
          _groupLast = groupLast;
          _inboxMore = list.length >= inboxPage;
          _prefs = prefs;
          _loading = false;
        });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 15.12.: Postfach seitenweise (je [inboxPage] Unterhaltungen), Rest beim Scrollen.
  bool _inboxMore = false;
  bool _inboxBusy = false;

  void _maybeMoreInbox(int i) {
    if (!_inboxMore || _inboxBusy || i < _items.length - 5) return;
    _inboxBusy = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final more = await context.store.api.inbox(offset: _all.length);
        if (!mounted) return;
        final have = {for (final c in _all) c.partner.id};
        setState(() {
          _all = [..._all, for (final c in more) if (!have.contains(c.partner.id)) c];
          _inboxMore = more.length >= inboxPage;
        });
      } catch (_) {
        // Beim nächsten Scrollen nochmal.
      } finally {
        _inboxBusy = false;
      }
    });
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
            title: 'Melde dich an, um mitzumachen.',
            action: 'Anmelden',
            onAction: () async {
              if (await ensureSignedIn(context)) _load();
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
      appBar: loclAppBar(_activity ? 'Mitteilungen' : (_requests ? 'Anfragen' : 'Nachrichten'), actions: [
        if (!_activity && (_requests || _all.any(_isRequest))) _requestToggle(),
        if (!_activity && !_requests) RoundIconButton(icon: Icons.edit_square, label: 'Neuer Chat', onPressed: _newChat),
      ]),
      body: Column(children: [
        if (_activity)
          const Expanded(child: ActivityList())
        else ...[
          // Belal 17.12.: oben die Connections als runde Reihe (grüner Punkt =
          // gerade online), darunter alle Chats in einer Liste: Direktchats
          // und Aktivitäts-Chats, nach der letzten Nachricht sortiert.
          _searchField(),
          if (!_requests && _query.isEmpty) _connectionsRow(),
          Expanded(child: _body()),
        ],
      ]),
    );
  }

  /// Aktivitäten, bei denen ich dabei bin oder die ich gestartet habe
  /// (Belal 13.12.), inkl. Gesuchen. Nur laufende oder kommende.
  List<LoclMeetup> _myMeetups() {
    final store = context.store;
    final now = store.now;
    final seen = <String>{};
    return [
      for (final m in [...store.meetups, ...store.allMeetups, ...store.gesuche])
        if (store.joinedMeetup(m) && seen.add(m.id) && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 6))))) m
    ];
  }

  /// Connections (beidseitig connected) als runde Reihe. Online zuerst.
  Widget _connectionsRow() {
    final store = context.store;
    return ValueListenableBuilder<Set<String>>(
      valueListenable: store.onlineNow,
      builder: (context, _, __) {
        final people = [..._connections]..sort((a, b) {
            final o = (store.isOnline(b.id) ? 1 : 0) - (store.isOnline(a.id) ? 1 : 0);
            return o != 0 ? o : a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
          });
        return Container(
          padding: const EdgeInsets.only(top: 2, bottom: 10),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: LoclColors.line))),
          child: SizedBox(
            height: textScaled(context, 86),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: people.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                // Belal 18.12.: vorne immer ein Plus-Kreis, auch ohne
                // Connections, damit die Reihe nie fehlt.
                if (i == 0) return _connectBubble();
                final p = people[i - 1];
                final on = store.isOnline(p.id);
                return Semantics(
                  button: true,
                  label: on ? '${p.firstName}, gerade online. Chat öffnen' : '${p.firstName}. Chat öffnen',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => _openDm(p),
                    child: SizedBox(
                      width: 62,
                      child: Column(children: [
                        Stack(clipBehavior: Clip.none, children: [
                          personAvatarOf(p, size: 58),
                          if (on)
                            Positioned(
                              right: 1,
                              bottom: 1,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF34C759),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: LoclColors.white, width: 2.5),
                                ),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 5),
                        Text(p.firstName, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                            style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.ink)),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// Erster Kreis der Reihe: zu den Connections (Leute finden, connecten).
  Widget _connectBubble() => Semantics(
        button: true,
        label: 'Leute finden und connecten',
        excludeSemantics: true,
        child: Pressable(
          onTap: () async {
            await LoclRoutes.friends(context);
            if (mounted) _load();
          },
          child: SizedBox(
            width: 62,
            child: Column(children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(shape: BoxShape.circle, color: LoclColors.ink.withValues(alpha: 0.06)),
                child: Icon(Icons.add_rounded, size: 28, color: LoclColors.ink),
              ),
              const SizedBox(height: 5),
              Text('Finden', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.ink)),
            ]),
          ),
        ),
      );

  /// Bild für einen Aktivitäts-Chat: Foto der Aktivität, sonst Foto vom Ort,
  /// sonst das Symbol der Aktivität.
  Widget _meetupImage(LoclMeetup m) {
    final store = context.store;
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final url = m.imageUrl ?? (spot == null ? null : store.coverFor(spot));
    Widget icon() => ColoredBox(
          color: activitySurface(m.activity),
          child: Center(child: Icon(activityIcon(m.activity ?? ''), size: 22, color: LoclColors.ink)),
        );
    return ClipOval(
      child: SizedBox(
        width: 46,
        height: 46,
        child: url == null ? icon() : NetImage(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => icon()),
      ),
    );
  }

  Widget _meetupTile(LoclMeetup m) {
    final store = context.store;
    final last = _meetupLast[m.id];
    final now = store.now;
    final sub = last == null
        ? (m.isGesuch ? 'Gesuch · ${m.joiners.length + 1} dabei' : '${meetupWhen(m, now)} · ${m.joiners.length + 1} dabei')
        : '${last.sender.id == store.userId ? 'Du' : last.sender.firstName}: ${plainMessage(last.body)}';
    return ListTile(
      leading: _meetupImage(m),
      title: Text(meetupText(context, m), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
      subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: LoclColors.grey)),
      trailing: last == null ? null : _trailing(_ago(last.createdAt, now)),
      onTap: () async {
        await MeetupChatScreen.open(context, m);
        await Future.delayed(const Duration(milliseconds: 450));
        if (mounted) _load();
      },
    );
  }

  Widget _groupTile(LoclGroup g) {
    final store = context.store;
    final last = _groupLast[g.id]!;
    return ListTile(
      leading: ClipOval(child: GroupPhoto(g, width: 46, height: 46)),
      title: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
      subtitle: Text('${last.sender.id == store.userId ? 'Du' : last.sender.firstName}: ${plainMessage(last.body)}',
          maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: LoclColors.grey)),
      trailing: _trailing(_ago(last.createdAt, store.now)),
      onTap: () async {
        await LoclRoutes.groupChat(context, g);
        await Future.delayed(const Duration(milliseconds: 450));
        if (mounted) _load();
      },
    );
  }

  /// Rechts in jeder Zeile: Uhrzeit oben, darunter Ungelesen-Zahl/Punkt
  /// (Belal 18.12., wie WhatsApp).
  Widget _trailing(String time, {bool unread = false, bool muted = false, bool pinned = false, int count = 0}) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(time,
              style: LoclType.meta.copyWith(
                  fontSize: 12,
                  color: unread && !muted ? LoclColors.pink : LoclColors.grey,
                  fontWeight: unread ? FontWeight.w700 : FontWeight.w500)),
          const SizedBox(height: 5),
          SizedBox(
            height: 20,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (pinned) Icon(Icons.push_pin_rounded, size: 15, color: LoclColors.grey),
              if (unread) ...[
                if (pinned) const SizedBox(width: 6),
                Container(
                  constraints: BoxConstraints(minWidth: count > 0 ? 20 : 11, minHeight: count > 0 ? 20 : 11),
                  padding: EdgeInsets.symmetric(horizontal: count > 0 ? 6 : 0),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: muted ? LoclColors.grey : LoclColors.pink, borderRadius: BorderRadius.circular(999)),
                  child: count > 0
                      ? Text('$count', style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.pureWhite, fontWeight: FontWeight.w700))
                      : null,
                ),
              ],
            ]),
          ),
        ],
      );

  static String _ago(DateTime t, DateTime now) {
    final d = now.difference(t);
    if (d.inMinutes < 1) return 'jetzt';
    if (d.inMinutes < 60) return '${d.inMinutes} Min.';
    if (d.inHours < 24 && t.day == now.day) return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (d.inDays < 7) return const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][t.weekday - 1];
    return '${t.day}.${t.month}.';
  }

  /// Abbinder nur bei wenigen Chats und ohne Suche.
  bool _showFooter(int count) {
    if (_requests || widget.embedded || _query.isNotEmpty || count >= 4) return false;
    return true;
  }

  Widget _footerTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 6),
        child: Text(t, style: LoclType.textStrong.copyWith(fontSize: 18, fontWeight: FontWeight.w800)),
      );

  /// Belal 18.12.: unter wenigen Chats "Schreib mal" (Connections ohne Chat)
  /// und "Leute, die du kennen könntest" (3 am Tag). Fett, ohne Erklärtexte.
  Widget _footer(Set<String> chatted) {
    final store = context.store;
    final write = [for (final p in _connections) if (!chatted.contains(p.id)) p].take(5).toList();
    final today = [for (final s in store.peopleToday) if (!store.isFollowing(s.person.id)) s];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (write.isNotEmpty) ...[
        _footerTitle('Schreib mal'),
        for (final p in write)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            leading: personAvatarOf(p, size: 50),
            title: Text(p.displayName, style: LoclType.textStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Text('Schreiben', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 15)),
            onTap: () => _openDm(p),
          ),
      ],
      if (today.isNotEmpty) ...[
        _footerTitle('Leute, die du kennen könntest'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [for (final s in today) PeopleSuggestionTile(s: s)]),
        ),
      ],
      // Noch niemand zum Anschreiben: ein klarer Block statt leerer Fläche.
      if (write.isEmpty && today.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 48, 32, 0),
          child: Column(children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(shape: BoxShape.circle, color: LoclColors.pink.withValues(alpha: 0.12)),
              child: Center(child: DaleIcon(DaleIcons.friends, size: 34, color: LoclColors.pink)),
            ),
            const SizedBox(height: 16),
            Text('Finde deine Leute.', textAlign: TextAlign.center,
                style: LoclType.textStrong.copyWith(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            LoclButton(
              label: '🙌 Leute finden',
              height: 46,
              onPressed: () async {
                await LoclRoutes.friends(context);
                if (mounted) _load();
              },
            ),
          ]),
        ),
    ]);
  }

  Widget _body({double bottom = 0}) {
    // Belal 17.12.: Direkt- und Aktivitäts-Chats in einer Liste, angepinnte
    // Direktchats oben, sonst nach der letzten Nachricht.
    final q = _query;
    final dms = [
      for (final c in _items)
        if (q.isEmpty || _matchPerson(c.partner) || plainMessage(c.last.body).toLowerCase().contains(q)) c
    ];
    final meetups = _requests || widget.embedded
        ? const <LoclMeetup>[]
        : [for (final m in _myMeetups()) if (q.isEmpty || meetupText(context, m).toLowerCase().contains(q)) m];
    final groups = _requests || widget.embedded
        ? const <LoclGroup>[]
        : [
            for (final g in context.store.myGroups)
              if (_groupLast.containsKey(g.id) && (q.isEmpty || g.name.toLowerCase().contains(q))) g
          ];
    DateTime at(Object e) => switch (e) {
          Conversation c => c.last.createdAt,
          LoclGroup g => _groupLast[g.id]?.createdAt ?? DateTime(2000),
          _ => _meetupLast[(e as LoclMeetup).id]?.createdAt ?? DateTime(2000),
        };
    final entries = <Object>[...dms, ...meetups, ...groups]..sort((a, b) {
        final pa = a is Conversation && _pinned(a), pb = b is Conversation && _pinned(b);
        if (pa != pb) return pa ? -1 : 1;
        return at(b).compareTo(at(a));
      });
    // Build 72: Zeilen-Platzhalter wie die echten Chats statt Lade-Kreisel.
    return _loading
          ? SingleChildScrollView(padding: EdgeInsets.only(bottom: bottom), child: const SkeletonList(count: 8))
          : RefreshIndicator(
              onRefresh: _load,
              child: entries.isEmpty && (q.isNotEmpty || _requests || widget.embedded)
                  ? ListView(padding: EdgeInsets.only(bottom: bottom), children: [
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: EmptyLine(
                            q.isNotEmpty ? 'Nichts gefunden' : (_requests ? 'Keine offenen Anfragen' : 'Noch keine Nachrichten'),
                            icon: DaleIcons.chat, center: true),
                      ),
                    ])
                  : ListView.separated(
                      padding: EdgeInsets.only(bottom: bottom + 24),
                      // Belal 18.12.: bei wenigen Chats unten Vorschläge,
                      // damit die Seite nie leer wirkt.
                      itemCount: entries.length + (_showFooter(entries.length) ? 1 : 0),
                      separatorBuilder: (_, i) => i >= entries.length - 1
                          ? const SizedBox.shrink()
                          : Divider(height: 1, color: LoclColors.line, indent: 76),
                      itemBuilder: (_, i) {
                        if (i == entries.length) return _footer({for (final c in dms) c.partner.id});
                        final e = entries[i];
                        if (e is LoclMeetup) return _meetupTile(e);
                        if (e is LoclGroup) return _groupTile(e);
                        final c = e as Conversation;
                        _maybeMoreInbox(dms.indexOf(c));
                        final p = _pref(c);
                        final unread = _unread(c);
                        final muted = p.muted(DateTime.now());
                        return Slidable(
                          key: ValueKey('chat-${c.partner.id}'),
                          // Nach rechts wischen: gelesen/ungelesen, anpinnen.
                          startActionPane: ActionPane(
                            motion: const DrawerMotion(),
                            extentRatio: 0.44,
                            children: [
                              SlidableAction(
                                onPressed: (_) => _toggleRead(c),
                                backgroundColor: const Color(0xFF3478F6),
                                foregroundColor: LoclColors.pureWhite,
                                icon: unread ? Icons.mark_chat_read_outlined : Icons.mark_chat_unread_outlined,
                                label: unread ? 'Gelesen' : 'Ungelesen',
                              ),
                              SlidableAction(
                                onPressed: (_) => _togglePin(c),
                                backgroundColor: const Color(0xFF8E8E93),
                                foregroundColor: LoclColors.pureWhite,
                                icon: p.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                                label: p.pinned ? 'Lösen' : 'Anpinnen',
                              ),
                            ],
                          ),
                          // Nach links wischen: stummschalten, löschen.
                          endActionPane: ActionPane(
                            motion: const DrawerMotion(),
                            extentRatio: 0.44,
                            children: [
                              SlidableAction(
                                onPressed: (_) => _toggleMute(c),
                                backgroundColor: const Color(0xFF5E5CE6),
                                foregroundColor: LoclColors.pureWhite,
                                icon: muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                                label: muted ? 'Ton an' : 'Stumm',
                              ),
                              SlidableAction(
                                onPressed: (_) => _hide(c),
                                backgroundColor: const Color(0xFFE5484D),
                                foregroundColor: LoclColors.pureWhite,
                                icon: Icons.delete_outline_rounded,
                                label: 'Löschen',
                              ),
                            ],
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                            leading: personAvatarOf(c.partner, size: 50),
                            title: Row(children: [
                              Flexible(
                                  child: Text(c.partner.name,
                                      style: LoclType.textStrong.copyWith(fontWeight: unread ? FontWeight.w800 : null),
                                      overflow: TextOverflow.ellipsis)),
                              if (muted) ...[
                                const SizedBox(width: 4),
                                Icon(Icons.notifications_off_outlined, size: 15, color: LoclColors.grey),
                              ],
                            ]),
                            subtitle: Text(plainMessage(c.last.body),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: LoclType.meta.copyWith(
                                    color: unread ? LoclColors.ink : LoclColors.grey,
                                    fontWeight: unread ? FontWeight.w700 : FontWeight.w500)),
                            trailing: _trailing(_ago(c.last.createdAt, context.store.now),
                                unread: unread, muted: muted, pinned: p.pinned, count: c.unread),
                            onTap: () async {
                              if (p.unread) {
                                setState(() => _prefs = {..._prefs, c.partner.id: ChatPref(pinned: p.pinned, mutedUntil: p.mutedUntil, hiddenBefore: p.hiddenBefore)});
                                unawaited(context.store.api.setChatPref(c.partner.id, unread: false).catchError((_) {}));
                              }
                              // Erst nach dem Zurück-Wischen neu laden: vorher
                              // baute die Liste mitten in der Bewegung neu auf
                              // und die Animation verschluckte Bilder.
                              await _openDm(c.partner);
                            },
                          ),
                        );
                      },
                    ),
          );
  }
}


/// Blatt "Neuer Chat": Connections durchsuchen und anschreiben.
class _NewChatSheet extends StatefulWidget {
  const _NewChatSheet({required this.people});
  final List<LoclPerson> people;
  @override
  State<_NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends State<_NewChatSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = [
      for (final p in widget.people)
        if (q.isEmpty || p.displayName.toLowerCase().contains(q) || (p.username?.toLowerCase().contains(q) ?? false)) p
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Text('Neuer Chat', style: LoclType.pageTitle),
        ),
        if (widget.people.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              inputFormatters: [LengthLimitingTextInputFormatter(40)],
              decoration: InputDecoration(
                hintText: 'Connection suchen',
                prefixIcon: Icon(Icons.search_rounded, color: LoclColors.grey),
                filled: true,
                fillColor: LoclColors.ink.withValues(alpha: 0.06),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
        Expanded(
          child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
            if (widget.people.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text('Schreiben kannst du deinen Connections.', style: LoclType.textStrong.copyWith(fontSize: 16)),
              ),
            for (final p in list)
              ListTile(
                leading: personAvatarOf(p, size: 44),
                title: Text(p.displayName, style: LoclType.textStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: p.handle.isEmpty ? null : Text(p.handle, style: LoclType.meta, maxLines: 1),
                onTap: () => Navigator.of(context).pop(p),
              ),
            ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(shape: BoxShape.circle, color: LoclColors.ink.withValues(alpha: 0.06)),
                child: Icon(Icons.person_add_alt_1_rounded, color: LoclColors.ink),
              ),
              title: Text('Leute finden', style: LoclType.textStrong),
              onTap: () {
                Navigator.of(context).pop();
                LoclRoutes.friends(context);
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Platzhalter im Chat: ein paar Blasen links und rechts, unten ausgerichtet
/// wie ein echter Verlauf (Build 72, statt Lade-Kreisel).
class _ChatSkeleton extends StatelessWidget {
  const _ChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const rows = [(false, 180.0), (false, 120.0), (true, 150.0), (false, 210.0), (true, 100.0), (true, 170.0)];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
        for (final (mine, w) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: SkeletonBox(width: w, height: 38, radius: 18)),
          ),
      ]),
    );
  }
}


/// Lädt Personen seitenweise (je [page]) und reicht "mehr laden" an die Liste.
class _PagedMembers extends StatefulWidget {
  const _PagedMembers({required this.load, required this.builder});
  final Future<List<LoclPerson>> Function(int offset) load;
  final Widget Function(BuildContext context, List<LoclPerson> people, VoidCallback more) builder;
  static const page = 50;

  @override
  State<_PagedMembers> createState() => _PagedMembersState();
}

class _PagedMembersState extends State<_PagedMembers> {
  List<LoclPerson>? _people;
  bool _busy = false, _end = false;

  @override
  void initState() {
    super.initState();
    _more();
  }

  void _more() {
    if (_busy || _end) return;
    _busy = true;
    Future(() async {
      try {
        final got = await widget.load(_people?.length ?? 0);
        if (!mounted) return;
        final have = {for (final p in _people ?? const <LoclPerson>[]) p.id};
        setState(() {
          _people = [...?_people, for (final p in got) if (!have.contains(p.id)) p];
          _end = got.length < _PagedMembers.page;
        });
      } catch (_) {
        if (mounted && _people == null) setState(() => _people = const []);
      } finally {
        _busy = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    if (people == null) return const SingleChildScrollView(child: SkeletonList(count: 8));
    return widget.builder(context, people, _more);
  }
}
