import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';

/// Eine Liste mit ihren Spots in Reihenfolge.
class ListScreen extends StatefulWidget {
  const ListScreen({super.key, required this.list});
  final LoclList list;

  @override
  State<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends State<ListScreen> {
  late LoclList _list = widget.list;
  List<LoclSpot> _spots = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      final fresh = await store.api.list(_list.id);
      if (fresh != null) _list = fresh;
      final spots = await store.fetchSpots(_list.spotIds);
      await store.ensureInfo(spots);
      if (mounted) setState(() => _spots = spots);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(LoclSpot s) async {
    await context.store.api.removeFromList(_list.id, s.id);
    await _load();
  }

  Future<void> _follow() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Listen zu folgen.')) return;
    if (!mounted) return;
    await context.store.toggleListFollow(_list);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mine = _list.owner.id == store.userId;
    final follows = store.followsList(_list.id);
    final fg = LoclColors.onColor(_list.color);
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [ListView(padding: EdgeInsets.zero, children: [
        Container(
          color: _list.color,
          padding: EdgeInsets.fromLTRB(20, top + 70, 20, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LISTE · ${_list.spotIds.length} SPOTS', style: LoclType.label.copyWith(color: fg)),
            const SizedBox(height: 6),
            Text(_list.title, style: LoclType.title.copyWith(fontSize: 34, color: fg)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GestureDetector(onTap: mine ? null : () => LoclRoutes.person(context, _list.owner), child: personAvatarOf(_list.owner, size: 44)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(mine ? 'Deine Liste' : _list.owner.displayName, style: LoclType.textStrong),
                  Text('${_list.followers} folgen dieser Liste', style: LoclType.meta),
                ]),
              ),
              RoundIconButton(
                icon: Icons.ios_share_rounded, label: 'Teilen',
                onPressed: () => SharePlus.instance.share(ShareParams(
                    text: '${_list.title} auf dale:\n${_spots.where((s) => s.hasName).map((s) => '• ${s.name}').join('\n')}')),
              ),
              if (!mine) ...[
                const SizedBox(width: 8),
                LoclButton(
                  label: follows ? 'Gefolgt' : 'Folgen',
                  variant: follows ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                  onPressed: _follow,
                ),
              ],
            ]),
            if (_list.description != null && _list.description!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_list.description!, style: LoclType.text),
            ],
            const SizedBox(height: 16),
            if (_loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: LoclColors.pink))),
            if (!_loading && _spots.isEmpty)
              Text(mine ? 'Noch leer. Speichere Spots über das Lesezeichen auf einer Spot-Seite.' : 'Diese Liste ist noch leer.',
                  style: LoclType.meta),
            for (var i = 0; i < _spots.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  padding: const EdgeInsets.all(8),
                  onTap: () => LoclRoutes.spot(context, _spots[i]),
                  child: Row(children: [
                    Container(
                      width: 56, height: 56, alignment: Alignment.center,
                      decoration: BoxDecoration(color: _spots[i].mood.color, borderRadius: BorderRadius.circular(16)),
                      child: Text('${i + 1}', style: LoclType.heading.copyWith(color: _spots[i].mood.onColor)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_spots[i].name, style: LoclType.card.copyWith(fontSize: 17), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(_spots[i].meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    if (mine)
                      IconButton(
                        tooltip: 'Aus Liste entfernen',
                        icon: Icon(Icons.close_rounded, color: LoclColors.grey),
                        onPressed: () => _remove(_spots[i]),
                      ),
                  ]),
                ),
              ),
            if (_spots.isNotEmpty) const GoogleAttribution(),
          ]),
        ),
      ]),
        Positioned(left: 14, top: top + 8, child: const BackButtonRound(glass: true)),
      ]),
    );
  }
}

