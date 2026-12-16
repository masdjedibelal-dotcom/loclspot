import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/invite.dart';
import '../widgets/people_parts.dart';

/// People (Belal 16.12.): oben "Heute für dich" (3 Vorschläge pro Tag),
/// darunter alle, denen du ein High Five gegeben hast (durchsuchbar),
/// dann neue Leute per Nutzername. Einladen klein oben rechts.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<LoclPerson> _results = [];
  List<LoclPerson>? _friends;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _q.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadFriends();
      if (mounted) context.store.loadPeopleToday();
    });
  }

  /// Belal 16.12.: oben die Verbundenen (gegenseitiges High Five), darunter
  /// die Vorschläge, dann wem du schon ein High Five gegeben hast.
  List<LoclPerson> _pending = [];

  void _loadFriends() {
    if (!mounted) return;
    final api = context.store.api;
    int byName(LoclPerson a, LoclPerson b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    Future.wait([api.followingPeople(), api.friendPeople()]).then((r) {
      final connected = r[1]..sort(byName);
      final ids = {for (final p in connected) p.id};
      if (mounted) setState(() {
        _friends = connected;
        _pending = [for (final p in r[0]..sort(byName)) if (!ids.contains(p.id)) p];
      });
    }).catchError((_) {
      if (mounted) setState(() => _friends = []);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(v));
  }

  Future<void> _search(String v) async {
    final term = v.trim().replaceFirst('@', '');
    if (term.length < 2) {
      setState(() => _results = []);
      return;
    }
    setState(() => _searching = true);
    try {
      final r = await context.store.api.searchPeople(term);
      if (!mounted) return;
      setState(() => _results = r.where((p) => p.id != context.store.userId).toList());
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Suche hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _invite() => inviteToDale(context);

  Future<void> _follow(LoclPerson p) async {
    await giveHighFive(context, p);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final q = _q.text.trim().toLowerCase().replaceFirst('@', '');
    final friends = (_friends ?? const <LoclPerson>[])
        .where((p) => q.isEmpty || p.displayName.toLowerCase().contains(q) || (p.username?.toLowerCase().contains(q) ?? false))
        .toList();
    bool match(LoclPerson p) => q.isEmpty || p.displayName.toLowerCase().contains(q) || (p.username?.toLowerCase().contains(q) ?? false);
    final pending = _pending.where(match).toList();
    final friendIds = {for (final p in [...?_friends, ..._pending]) p.id};
    final others = _results.where((p) => !friendIds.contains(p.id)).toList();

    Widget row(LoclPerson p, {bool friend = true}) => InkWell(
          onTap: () => LoclRoutes.person(context, p),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              personAvatarOf(p, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
                  if (p.handle.isNotEmpty) Text(p.handle, maxLines: 1, style: LoclType.meta),
                ]),
              ),
              // Nachrichten laufen übers Profil (erst nach gegenseitigem High Five).
              if (friend)
                Icon(Icons.chevron_right_rounded, color: LoclColors.grey)
              else
                LoclButton(
                  label: store.isFollowing(p.id) ? '🙌 Angefragt' : '🙌 Connecten',
                  height: 36,
                  variant: store.isFollowing(p.id) ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                  onPressed: store.isFollowing(p.id) ? null : () => _follow(p),
                ),
            ]),
          ),
        );

    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Connections', actions: [
        RoundIconButton(icon: Icons.ios_share_rounded, label: 'Einladung teilen', onPressed: _invite),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _q,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: loclInput('Connections oder neue Leute suchen', hint: 'Name oder @nutzername')
                .copyWith(prefixIcon: const Icon(Icons.search_rounded), counterText: '', isDense: true),
          ),
        ),
        Expanded(
          child: _friends == null
              ? const SingleChildScrollView(child: SkeletonList(count: 8))
              : ListView(padding: const EdgeInsets.only(bottom: 40), children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text(
                      _friends!.isEmpty ? 'Noch niemand connected' : 'Deine Connections · ${_friends!.length}',
                      style: LoclType.meta.copyWith(fontSize: 13),
                    ),
                  ),
                  if (_friends!.isEmpty && q.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text('Drückt ihr beide auf 🙌 Connecten, seid ihr connected.', style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
                    ),
                  for (final p in friends) row(p),
                  // Darunter die Vorschläge (nur ohne Suche).
                  if (q.isEmpty) const _TodayForYou(),
                  if (pending.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                      child: Text('Angefragt · ${pending.length}', style: LoclType.meta.copyWith(fontSize: 13)),
                    ),
                    for (final p in pending) row(p),
                  ],
                  if (q.length >= 2)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                      child: Row(children: [
                        Expanded(child: Text('Neue Leute auf dale', style: LoclType.meta.copyWith(fontSize: 13))),
                        if (_searching) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: LoclColors.pink)),
                      ]),
                    ),
                  for (final p in others) row(p, friend: false),
                  // Einladen klein ganz unten.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: Center(
                      child: TextButton.icon(
                        onPressed: _invite,
                        icon: const Icon(Icons.ios_share_rounded, size: 18),
                        label: Text(
                          q.length >= 2 && others.isEmpty && friends.isEmpty && !_searching ? 'Niemand gefunden. Person einladen' : 'Leute zu dale einladen',
                          style: LoclType.textStrong.copyWith(fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                ]),
        ),
      ]),
    );
  }
}


/// "Heute für dich": 3 Vorschläge pro Tag, um 9 Uhr neu (Belal 16.12.: dezent,
/// kein Dating-Überschuss).
class _TodayForYou extends StatelessWidget {
  const _TodayForYou();

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final list = store.peopleToday;
    if (!store.peopleLoaded) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Leute, die du kennen könntest', style: LoclType.textStrong.copyWith(fontSize: 16)),
        const SizedBox(height: 2),
        Text('Noch keine Connections, aber ihr habt was gemeinsam.', style: LoclType.meta.copyWith(fontSize: 13)),
        const SizedBox(height: 6),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Heute haben wir niemanden für dich. Je mehr Interessen und Lieblingsspots du angibst, desto besser passen die Vorschläge.',
              style: LoclType.meta.copyWith(fontSize: 13),
            ),
          )
        else
          for (final s in list) PeopleSuggestionTile(s: s),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text('Morgen um 9 Uhr kommen 3 neue Vorschläge.', style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.grey)),
        ),
        Divider(color: LoclColors.line, height: 1),
      ]),
    );
  }
}
