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

/// Freunde finden: per Nutzername suchen oder per WhatsApp/SMS/Link einladen.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<LoclPerson> _results = [];
  bool _searching = false;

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
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          Row(children: [
            const BackButtonRound(),
            const SizedBox(width: 12),
            Text('Freunde finden', style: LoclType.heading),
          ]),
          const SizedBox(height: 16),
          SoftCard(
            color: LoclColors.cream,
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Lade deine Leute ein', style: LoclType.card.copyWith(fontSize: 18)),
              const SizedBox(height: 6),
              Text('Schick einen Link per WhatsApp, SMS oder Mail. Wer sich anmeldet, findet dich über deinen Nutzernamen.',
                  style: LoclType.text),
              const SizedBox(height: 12),
              LoclButton(label: 'Einladung teilen', icon: Icons.ios_share_rounded, expand: true, onPressed: _invite),
            ]),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _q,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: loclInput('Name oder @nutzername').copyWith(prefixIcon: const Icon(Icons.search_rounded)),
          ),
          const SizedBox(height: 12),
          if (_searching) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(color: LoclColors.pink))),
          if (!_searching && _q.text.trim().length >= 2 && _results.isEmpty)
            Text('Niemand gefunden. Lade die Person doch ein.', style: LoclType.meta),
          for (final p in _results)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                padding: const EdgeInsets.all(10),
                onTap: () => LoclRoutes.person(context, p),
                child: Row(children: [
                  personAvatarOf(p, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.displayName, style: LoclType.card.copyWith(fontSize: 16)),
                      if (p.handle.isNotEmpty) Text(p.handle, style: LoclType.meta),
                    ]),
                  ),
                  LoclButton(
                    label: store.isFollowing(p.id) ? 'Folgst du' : 'Folgen',
                    variant: store.isFollowing(p.id) ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                    onPressed: () => _follow(p),
                  ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
