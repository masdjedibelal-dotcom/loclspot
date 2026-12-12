import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';

/// Freunde: alle, denen du folgst (durchsuchbar, auch bei 1000), darunter neue
/// Leute per Nutzername. Einladen klein oben rechts.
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFriends());
  }

  void _loadFriends() {
    if (!mounted) return;
    context.store.api.followingPeople().then((p) {
      p.sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
      if (mounted) setState(() => _friends = p);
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
      if (mounted) showLoclSnack(context, 'Suche gerade nicht möglich.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _invite() {
    final me = context.store.me;
    final handle = (me?.username?.isNotEmpty ?? false) ? ' Such mich dort: @${me!.username}' : '';
    SharePlus.instance.share(ShareParams(
      text: 'Ich bin auf dale. Da siehst du, was gerade um dich los ist, und gehst einfach hin.$handle\nhttps://apps.apple.com/app/id6845815702',
      subject: 'Komm zu dale',
    ));
  }

  Future<void> _follow(LoclPerson p) async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Leuten zu folgen.')) return;
    if (!mounted) return;
    await context.store.toggleFollow(p.id);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final q = _q.text.trim().toLowerCase().replaceFirst('@', '');
    final friends = (_friends ?? const <LoclPerson>[])
        .where((p) => q.isEmpty || p.displayName.toLowerCase().contains(q) || (p.username?.toLowerCase().contains(q) ?? false))
        .toList();
    final friendIds = {for (final p in _friends ?? const <LoclPerson>[]) p.id};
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
              if (friend)
                RoundIconButton(icon: Icons.chat_bubble_outline_rounded, label: 'Nachricht', onPressed: () => LoclRoutes.dm(context, p))
              else
                LoclButton(
                  label: store.isFollowing(p.id) ? 'Folgst du' : 'Folgen',
                  height: 36,
                  variant: store.isFollowing(p.id) ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                  onPressed: () => _follow(p),
                ),
            ]),
          ),
        );

    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Freunde', actions: [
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
            decoration: loclInput('Freunde oder neue Leute suchen', hint: 'Name oder @nutzername')
                .copyWith(prefixIcon: const Icon(Icons.search_rounded), counterText: '', isDense: true),
          ),
        ),
        Expanded(
          child: _friends == null
              ? const Center(child: CircularProgressIndicator(color: LoclColors.pink))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 40),
                  itemCount: friends.length + others.length + 3,
                  itemBuilder: (context, i) {
                    // 0: Kopf Freunde, dann Freunde, dann Kopf Neue Leute, dann Treffer, zuletzt Einladen-Zeile.
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          _friends!.isEmpty ? 'Du folgst noch niemandem' : 'Deine Freunde · ${_friends!.length}',
                          style: LoclType.meta.copyWith(fontSize: 13),
                        ),
                      );
                    }
                    if (i <= friends.length) return row(friends[i - 1]);
                    final j = i - friends.length - 1;
                    if (j == 0) {
                      if (q.length < 2) return const SizedBox();
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                        child: Row(children: [
                          Expanded(child: Text('Neue Leute auf dale', style: LoclType.meta.copyWith(fontSize: 13))),
                          if (_searching) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: LoclColors.pink)),
                        ]),
                      );
                    }
                    if (j <= others.length) return row(others[j - 1], friend: false);
                    // Einladen klein ganz unten.
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                      child: Center(
                        child: TextButton.icon(
                          onPressed: _invite,
                          icon: const Icon(Icons.ios_share_rounded, size: 18),
                          label: Text(
                            q.length >= 2 && others.isEmpty && friends.isEmpty && !_searching ? 'Niemand gefunden. Person einladen' : 'Freunde zu dale einladen',
                            style: LoclType.textStrong.copyWith(fontSize: 14),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
