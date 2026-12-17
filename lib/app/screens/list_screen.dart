import 'dart:async';
import 'package:flutter/material.dart';
import '../widgets/story_share.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/list_media.dart';
import '../widgets/add_spots_sheet.dart';
import '../data/start_areas.dart';

/// Eine Liste mit ihren Spots in Reihenfolge.
class ListScreen extends StatefulWidget {
  const ListScreen({super.key, required this.list, this.draft = false});
  final LoclList list;

  /// Gerade neu angelegt: erst bearbeiten, unten "Veröffentlichen" (Belal 14.12.).
  final bool draft;

  /// Langsamer Zoom im Magazin (in Tests aus).
  static bool animate = true;

  @override
  State<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends State<ListScreen> {
  late LoclList _list = widget.list;
  List<LoclSpot> _spots = [];
  bool _loading = true;
  bool _sorting = false;
  late bool _draft = widget.draft;
  late bool _public = true;

  /// Öffentlich (alle sehen sie) oder privat (nur du) speichern.
  Future<void> _publish() async {
    try {
      await context.store.api.updateList(_list.id, isPublic: _public);
      if (!mounted) return;
      setState(() {
        _draft = false;
        _list = LoclList(
          id: _list.id,
          title: _list.title,
          owner: _list.owner,
          description: _list.description,
          spotIds: _list.spotIds,
          isPublic: _public,
          followers: _list.followers,
          coverUrl: _list.coverUrl,
          entries: _list.entries,
          addedAt: _list.addedAt,
        );
      });
      unawaited(context.store.refreshMyLists());
      showLoclSnack(context, _public ? 'Liste ist veröffentlicht.' : 'Liste ist privat gespeichert.');
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  Widget _publishBar() => Container(
        padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.paddingOf(context).bottom + 12),
        decoration: BoxDecoration(
          color: LoclColors.white,
          border: Border(top: BorderSide(color: LoclColors.line)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            for (final (pub, label, icon) in [(true, 'Öffentlich', Icons.public_rounded), (false, 'Privat', Icons.lock_outline_rounded)]) ...[
              Expanded(
                child: Pressable(
                  onTap: () => setState(() => _public = pub),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _public == pub ? const Color(0xFF111111) : LoclColors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _public == pub ? const Color(0xFF111111) : LoclColors.line),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 18, color: _public == pub ? Colors.white : LoclColors.ink),
                      const SizedBox(width: 6),
                      Text(label, style: LoclType.textStrong.copyWith(fontSize: 14, color: _public == pub ? Colors.white : LoclColors.ink)),
                    ]),
                  ),
                ),
              ),
              if (pub) const SizedBox(width: 8),
            ],
          ]),
          const SizedBox(height: 6),
          Text(_public ? 'Alle sehen die Liste und können sie mögen.' : 'Nur du siehst die Liste.',
              style: LoclType.meta.copyWith(fontSize: 12)),
          const SizedBox(height: 10),
          LoclButton(
            label: _public ? 'Veröffentlichen' : 'Privat speichern',
            icon: _public ? Icons.send_rounded : Icons.check_rounded,
            expand: true,
            onPressed: _spots.isEmpty ? null : _publish,
          ),
        ]),
      );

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
      // Ohne Namen ("…") nicht zeigen; einmal nachladen (Belal 13.12.).
      if (spots.any((s) => !s.hasName)) await store.ensureInfo(spots);
      if (mounted) setState(() => _spots = spots);
      await store.ensureCovers(spots);
      if (mounted) setState(() {});
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeCover() async {
    try {
      final r = await pickAndUploadListMedia(context, allowVideo: false);
      if (r == null || !mounted) return;
      await context.store.api.updateList(_list.id, coverUrl: r.$1);
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Speichern hat nicht geklappt. Versuch es gleich nochmal.')));
    }
  }

  Future<void> _editEntry(LoclSpot s) async {
    if (await editListEntry(context, _list, s)) await _load();
  }

  Future<void> _remove(LoclSpot s) async {
    setState(() => _spots = [
          for (final x in _spots)
            if (x.id != s.id) x
        ]);
    try {
      await context.store.api.removeFromList(_list.id, s.id);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
    await _load();
  }

  Future<void> _addSpots() async {
    if (await addSpotsToList(context, _list)) {
      await _load();
      if (mounted) unawaited(context.store.refreshMyLists());
    }
  }

  Future<void> _saveOrder() async {
    setState(() => _sorting = false);
    try {
      await context.store.api.reorderList(_list.id, [for (final s in _spots) s.id]);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Speichern hat nicht geklappt. Versuch es gleich nochmal.');
    }
    await _load();
  }

  Future<void> _deleteList() async {
    final ok = await showGlassConfirm(context,
        title: 'Liste löschen?', text: '„${_list.title}“ verschwindet für alle, auch für die, die sie mögen.', action: 'Löschen');
    if (ok != true || !mounted) return;
    try {
      await context.store.api.deleteList(_list.id);
      if (!mounted) return;
      unawaited(context.store.refreshMyLists());
      Navigator.pop(context);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  /// Titel, Beschreibung und Titelbild ändern (nur wer die Liste erstellt hat).
  Future<void> _editList() async {
    final title = TextEditingController(text: _list.title);
    final desc = TextEditingController(text: _list.description ?? '');
    var pub = _list.isPublic;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(c).bottom),
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Liste bearbeiten', style: LoclType.pageTitle),
            const SizedBox(height: 14),
            TextField(controller: title, maxLength: 60, textCapitalization: TextCapitalization.sentences, decoration: loclInput('Titel')),
            const SizedBox(height: 8),
            TextField(
              controller: desc,
              maxLength: 280,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: loclInput('Beschreibung', hint: 'Worum geht es in der Liste?'),
            ),
            // Belal 14.12.: öffentlich oder privat (nicht im Entwurf, dort unten wählen).
            if (!_draft)
              StatefulBuilder(
                builder: (_, set) => SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: pub,
                  activeTrackColor: LoclColors.pink,
                  onChanged: (v) => set(() => pub = v),
                  secondary: Icon(pub ? Icons.public_rounded : Icons.lock_outline_rounded),
                  title: Text(pub ? 'Öffentlich' : 'Privat', style: LoclType.menu),
                  subtitle: Text(pub ? 'Alle sehen die Liste' : 'Nur du siehst die Liste', style: LoclType.meta),
                ),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add_photo_alternate_outlined),
              title: Text('Titelbild ändern', style: LoclType.menu),
              onTap: () {
                Navigator.pop(c, false);
                _changeCover();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE5484D)),
              title: Text('Liste löschen', style: LoclType.menu.copyWith(color: const Color(0xFFE5484D))),
              onTap: () {
                Navigator.pop(c, false);
                _deleteList();
              },
            ),
            const SizedBox(height: 8),
            LoclButton(label: 'Speichern', onPressed: () => Navigator.pop(c, true)),
          ]),
        ),
      ),
    );
    if (ok == true && title.text.trim().isNotEmpty && mounted) {
      try {
        await context.store.api.updateList(_list.id, title: title.text.trim(), description: desc.text, isPublic: _draft ? null : pub);
        await _load();
        if (mounted) unawaited(context.store.refreshMyLists());
      } catch (_) {
        if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
      }
    }
    title.dispose();
    desc.dispose();
  }

  /// "Kino · Isarvorstadt · 15 Min. zu Fuß" (Viertel statt "München-…").
  static String _kicker(LoclSpot s) {
    var area = districtAt(s.lat, s.lng) ?? s.info?.area ?? '';
    area = area.replaceFirst(RegExp(r'^München-'), '');
    if (area.contains('-')) area = area.split('-').first;
    return [s.categoryLabel, if (area.isNotEmpty && area != 'München') area, s.distanceText].where((e) => e.isNotEmpty).join(' · ');
  }

  void _openStory(int start) => Navigator.of(context).push(PageRouteBuilder(
        opaque: false,
        pageBuilder: (_, __, ___) => _ListStory(list: _list, spots: _spots, start: start),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(a), child: child)),
      ));

  int _likeDelta = 0;
  int get _likes => (_list.followers + _likeDelta).clamp(0, 1 << 30);

  Future<void> _follow() async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    final was = context.store.followsList(_list.id);
    await context.store.toggleListFollow(_list);
    if (!mounted) return;
    setState(() => _likeDelta += was ? -1 : 1);
    // Belal 15.12.: Gespeicherte Listen sind wie Playlists. Wer speichert,
    // bekommt Bescheid, wenn neue Orte dazukommen.
    showLoclSnack(context, was ? 'Nicht mehr gespeichert.' : 'Gespeichert. Wir sagen dir Bescheid, wenn neue Orte dazukommen.');
  }

  /// Bis zu drei Bilder der Liste: groß links, zwei klein rechts. Tipp
  /// startet die Story-Ansicht.
  Widget _coverBento(String? cover) {
    final store = context.store;
    final urls = <String>[
      if (_list.coverUrl != null) _list.coverUrl!,
      for (final s in _spots)
        if (store.coverFor(s) case final c? when c != _list.coverUrl) c,
    ].take(3).toList();
    Widget tile(String? url, {BorderRadius? r}) => ClipRRect(
          borderRadius: r ?? BorderRadius.circular(14),
          child: Container(
            color: _list.color,
            child: url == null ? null : NetImage(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
          ),
        );
    final big = tile(urls.firstOrNull, r: BorderRadius.circular(20));
    return GestureDetector(
      onTap: _spots.isEmpty ? null : () => _openStory(0),
      child: SizedBox(
        height: 230,
        child: Stack(children: [
          Positioned.fill(
            child: urls.length < 2
                ? big
                : Row(children: [
                    Expanded(flex: 3, child: big),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: Column(children: [
                        Expanded(child: tile(urls[1], r: BorderRadius.circular(20))),
                        if (urls.length > 2) ...[const SizedBox(height: 6), Expanded(child: tile(urls[2], r: BorderRadius.circular(20)))],
                      ]),
                    ),
                  ]),
          ),
          if (_spots.isNotEmpty)
            Positioned(
              left: 12,
              bottom: 12,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: LoclColors.pureWhite, borderRadius: BorderRadius.circular(18)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.play_arrow_rounded, color: Color(0xFF111111), size: 22),
                  const SizedBox(width: 4),
                  Text('Ansehen', style: LoclType.textStrong.copyWith(fontSize: 14, color: const Color(0xFF111111))),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mine = _list.owner.id == store.userId;
    final follows = store.followsList(_list.id);
    final top = MediaQuery.paddingOf(context).top;
    final desc = _list.description?.trim() ?? '';
    final cover = _list.coverUrl ?? (_spots.isNotEmpty ? store.coverFor(_spots.first) : null);
    return Scaffold(
      backgroundColor: LoclColors.white,
      bottomNavigationBar: _draft && mine ? _publishBar() : null,
      body: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          // Kopf (Belal 13.12.): erst Titel, dann Beschreibung, dann die
          // Bilder als Bento. Text auf Weiß, damit er gut lesbar ist.
          // Farbiger Kopf (Belal 13.12.: "Header war andere Farbe"): helle
          // Farbe je Liste, Titel und Beschreibung darauf, Bento darunter.
          Container(
            decoration: BoxDecoration(
              color: [LoclColors.lavender, LoclColors.butter, LoclColors.ice, LoclColors.mintLight, LoclColors.blush][_list.id.hashCode.abs() % 5],
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            padding: EdgeInsets.fromLTRB(20, top + 68, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${_draft ? 'Entwurf' : 'Liste'} · ${plural(_list.spotIds.length, 'Spot', 'Spots')}${!_draft && mine && !_list.isPublic ? ' · Privat' : ''}',
                  style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF555555))),
              const SizedBox(height: 6),
              Text(_list.title, style: LoclType.title.copyWith(fontSize: _list.title.length > 28 ? 28 : 34, color: const Color(0xFF111111), height: 1.08)),
              if (desc.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(desc, style: LoclType.text.copyWith(fontSize: 16, height: 1.45, color: const Color(0xFF111111))),
              ],
              const SizedBox(height: 16),
              _coverBento(cover),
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
                    Text(_likes == 0 ? 'Noch von niemandem gespeichert' : (_likes == 1 ? '1 Person hat sie gespeichert' : '$_likes Leute haben sie gespeichert'), style: LoclType.meta),
                  ]),
                ),
                RoundIconButton(
                  icon: Icons.ios_share_rounded,
                  label: 'Teilen',
                  onPressed: () {
                    final named = _spots.where((s) => s.hasName).toList();
                    shareAsStory(
                      context,
                      title: 'Liste teilen',
                      fileName: 'dale-liste',
                      text: '${_list.title} auf dale:\n${named.map((s) => '• ${s.name}').join('\n')}',
                      card: StoryCard(
                        imageUrl: _list.coverUrl ?? (named.isEmpty ? null : context.store.coverFor(named.first)),
                        kicker: 'Liste von ${_list.owner.firstName}',
                        title: _list.title,
                        subtitle: plural(named.length, 'Spot', 'Spots'),
                        lines: [for (final s in named.take(4)) s.name],
                      ),
                    );
                  },
                ),
                if (!mine) ...[
                  const SizedBox(width: 8),
                  // Belal 15.12.: Listen speichern wie Playlists. Gespeicherte Listen
                  // landen bei "Favoriten" (heben die Liste weiter im Ranking), neue
                  // Orte kommen als Mitteilung.
                  LoclButton(
                    label: follows ? 'Gespeichert' : 'Speichern',
                    icon: follows ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    variant: follows ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                    onPressed: _follow,
                  ),
                ],
              ]),
              if (mine) ...[
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: LoclButton(
                      label: _sorting ? 'Fertig' : 'Spot hinzufügen',
                      icon: _sorting ? Icons.check_rounded : Icons.add_rounded,
                      onPressed: _sorting ? _saveOrder : _addSpots,
                    ),
                  ),
                  if (_spots.length > 1 && !_sorting) ...[
                    const SizedBox(width: 8),
                    LoclButton(
                        label: 'Sortieren', icon: Icons.swap_vert_rounded, variant: LoclButtonVariant.soft, onPressed: () => setState(() => _sorting = true)),
                  ],
                ]),
              ],
              const SizedBox(height: 18),
              // Build 72: Platzhalter in Form der echten Ort-Karten (höchstens 2, mehr passt nicht);
              // leere Listen zeigen sofort den Leer-Hinweis statt Platzhalter.
              if (_loading && _spots.isEmpty && _list.spotIds.isNotEmpty)
                for (var i = 0; i < _list.spotIds.length.clamp(1, 2); i++) const _SpotCardSkeleton(),
              if ((!_loading || _list.spotIds.isEmpty) && _spots.isEmpty)
                mine
                    ? EmptyCard(
                        icon: Icons.add_location_alt_outlined,
                        title: 'Noch keine Spots in dieser Liste',
                        action: 'Spot hinzufügen',
                        onAction: _addSpots,
                      )
                    : Text('Diese Liste ist noch leer.', style: LoclType.meta),
              if (_sorting)
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  onReorderItem: (from, to) => setState(() {
                    final s = _spots.removeAt(from);
                    _spots.insert(to, s);
                  }),
                  children: [
                    for (var i = 0; i < _spots.length; i++)
                      ListTile(
                        key: ValueKey('sort-${_spots[i].id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: store.coverFor(_spots[i]) != null
                                ? NetImage(store.coverFor(_spots[i])!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SpotFallback(_spots[i]))
                                : SpotFallback(_spots[i]),
                          ),
                        ),
                        title: Text(_spots[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong),
                        subtitle: Text(_spots[i].meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: 'Aus Liste entfernen',
                            icon: const Icon(Icons.remove_circle_outline_rounded, color: Color(0xFFE5484D)),
                            onPressed: () => _remove(_spots[i]),
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle_rounded, color: LoclColors.grey)),
                          ),
                        ]),
                      ),
                  ],
                )
              else
                for (var i = 0; i < _spots.length; i++)
                  if (_spots[i].hasName)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Pressable(
                        onTap: () => _openStory(i),
                        // Jeder Ort als Karte: weiß, Rahmen, leichter Schatten (Belal 13.12.).
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
                          decoration: BoxDecoration(
                            color: LoclColors.card,
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(color: LoclColors.line),
                            boxShadow: LoclColors.dark ? null : const [BoxShadow(color: Color(0x0F111111), blurRadius: 14, offset: Offset(0, 4))],
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            // 1. Bild
                            AspectRatio(
                              aspectRatio: (_list.entries[_spots[i].id]?.media.length ?? 0) > 1 ? 1.0 : 4 / 3,
                              child: Container(
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(color: spotTileColor, borderRadius: BorderRadius.circular(22)),
                                child: Stack(fit: StackFit.expand, children: [
                                  if ((_list.entries[_spots[i].id]?.media.length ?? 0) > 1)
                                    // Mehrere Fotos/Videos: Bento-Raster, Tipp öffnet Vollbild.
                                    Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: LayoutBuilder(builder: (_, c) => MediaBento(items: _list.entries[_spots[i].id]!.media, height: c.maxHeight)),
                                    )
                                  else if (_list.entries[_spots[i].id]?.hasMedia == true)
                                    ListMedia(url: _list.entries[_spots[i].id]!.mediaUrl!, video: _list.entries[_spots[i].id]!.isVideo)
                                  else if (store.coverFor(_spots[i]) != null)
                                    NetImage(store.coverFor(_spots[i])!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                                  if (_list.entries[_spots[i].id]?.mediaCredit != null && (_list.entries[_spots[i].id]?.media.length ?? 0) <= 1)
                                    Positioned(
                                        left: 10,
                                        bottom: 8,
                                        right: 60,
                                        child: Align(alignment: Alignment.centerLeft, child: MediaCredit(_list.entries[_spots[i].id]!.mediaCredit!))),
                                  if (mine)
                                    Positioned(
                                      right: 6,
                                      top: 6,
                                      child: RoundIconButton(
                                          icon: Icons.edit_outlined, label: 'Text, Foto oder Video', glass: true, onPressed: () => _editEntry(_spots[i])),
                                    ),
                                ]),
                              ),
                            ),
                            // 2. Belal 14.12.: redaktionell wie ein Magazin. Nummer + Rubrik,
                            // großer Name, Notiz als Zitat mit Strich und Autor.
                            const SizedBox(height: 14),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                                Text((i + 1).toString().padLeft(2, '0'),
                                    style: LoclType.title.copyWith(fontSize: 22, color: LoclColors.pink, height: 1)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(_kicker(_spots[i]).toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: LoclColors.grey)),
                                ),
                                // Neu dazugekommen (letzte 7 Tage), nur bei fremden Listen.
                                if (!mine && _list.isNewSpot(_spots[i].id, store.now))
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(10)),
                                    child: Text('NEU', style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: LoclColors.pureWhite)),
                                  ),
                              ]),
                            ),
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(_spots[i].name, style: LoclType.title.copyWith(fontSize: 26, height: 1.08), maxLines: 2, overflow: TextOverflow.ellipsis),
                            ),
                            if (_list.entries[_spots[i].id]?.hasNote == true) ...[
                              const SizedBox(height: 12),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: IntrinsicHeight(
                                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                    Container(width: 3, decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(2))),
                                    const SizedBox(width: 12),
                                    // Belal 14.12.: kein Ersteller pro Ort, der steht oben.
                                    Expanded(
                                      child: Text(_list.entries[_spots[i].id]!.note!.trim(),
                                          style: LoclType.heading.copyWith(fontSize: 19, fontWeight: FontWeight.w600, height: 1.3)),
                                    ),
                                  ]),
                                ),
                              ),
                            ] else if (mine) ...[
                              const SizedBox(height: 6),
                              GestureDetector(
                                onTap: () => _editEntry(_spots[i]),
                                child: Text('+ Text, Foto oder Video hinzufügen',
                                    style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ]),
                        ),
                      ),
                    ),
              // Belal 17.12.: Quellen stehen in Einstellungen > Quellen & Bildnachweise.
            ]),
          ),
        ]),
        Positioned(left: 14, top: top + 8, child: const BackButtonRound(glass: true)),
        if (mine)
          Positioned(
            right: 14,
            top: top + 8,
            child: RoundIconButton(icon: Icons.edit_outlined, label: 'Liste bearbeiten', glass: true, onPressed: _editList),
          ),
      ]),
    );
  }
}

/// Belal 14.12.: statt Insta-Story ein Magazin zum Durchwischen. Senkrecht
/// wie ein Reel, jedes Foto mit langsamem Zoom und Parallaxe, große Nummer,
/// Text gleitet rein, rechts die Fortschrittspunkte.
class _ListStory extends StatefulWidget {
  const _ListStory({required this.list, required this.spots, required this.start});
  final LoclList list;
  final List<LoclSpot> spots;
  final int start;
  @override
  State<_ListStory> createState() => _ListStoryState();
}

class _ListStoryState extends State<_ListStory> {
  late final PageController _pages = PageController(initialPage: widget.start);
  late int _i = widget.start;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_i + 1 >= widget.spots.length) {
      Navigator.of(context).maybePop();
      return;
    }
    _pages.nextPage(duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final n = widget.spots.length;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: [
        NotificationListener<OverscrollNotification>(
          // Am Anfang nach unten ziehen = zu.
          onNotification: (o) {
            if (o.overscroll < -12 && _i == 0) Navigator.of(context).maybePop();
            return false;
          },
          child: PageView.builder(
            controller: _pages,
            scrollDirection: Axis.vertical,
            itemCount: n,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => AnimatedBuilder(
              animation: _pages,
              builder: (_, __) {
                final page = _pages.hasClients && _pages.position.haveDimensions ? (_pages.page ?? _i.toDouble()) : _i.toDouble();
                return _MagPage(
                  list: widget.list,
                  spot: widget.spots[i],
                  index: i,
                  count: n,
                  offset: page - i,
                  active: i == _i,
                  onTap: _next,
                );
              },
            ),
          ),
        ),
        // Kopf: wer die Liste gemacht hat, schließen.
        Positioned(
          left: 16,
          right: 8,
          top: top + 6,
          child: Row(children: [
            personAvatarOf(widget.list.owner, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.list.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(color: Colors.white, fontSize: 16)),
                Text('von ${widget.list.owner.firstName}', style: LoclType.meta.copyWith(color: Colors.white.withValues(alpha: 0.8))),
              ]),
            ),
            IconButton(
              tooltip: 'Schließen',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ]),
        ),
        // Rechts: Fortschritt als Punkte (aktueller als langer Strich).
        Positioned(
          right: 10,
          top: 0,
          bottom: 0,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (var k = 0; k < n && k < 14; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  width: 4,
                  height: k == _i ? 22 : 6,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: k == _i ? 1 : 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _MagPage extends StatelessWidget {
  const _MagPage(
      {required this.list, required this.spot, required this.index, required this.count, required this.offset, required this.active, required this.onTap});
  final LoclList list;
  final LoclSpot spot;
  final int index;
  final int count;

  /// -1..1: wie weit die Seite gerade aus der Mitte geschoben ist.
  final double offset;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final entry = list.entries[spot.id];
    final img = store.coverFor(spot);
    final h = MediaQuery.sizeOf(context).height;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final o = offset.clamp(-1.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ClipRect(
        child: Stack(fit: StackFit.expand, children: [
          // Foto bewegt sich langsamer als die Seite (Parallaxe) und zoomt sanft.
          Transform.translate(
            offset: Offset(0, o * h * 0.35),
            child: SlowZoom(
              active: active,
              child: Container(
                color: spotTileColor,
                child: entry?.hasMedia == true
                    ? ListMedia(url: entry!.mediaUrl!, video: entry.isVideo)
                    : img == null
                        ? null
                        : NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99000000), Color(0x00000000), Color(0x22000000), Color(0xE6000000)],
                stops: [0, 0.22, 0.5, 1],
              ),
            ),
          ),
          // Text gleitet mit, etwas schneller als die Seite, und blendet aus.
          Positioned(
            left: 22,
            right: 40,
            bottom: bottom + 22,
            child: Opacity(
              opacity: (1 - o.abs() * 1.6).clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, o * -120),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('${(index + 1).toString().padLeft(2, '0')} / ${count.toString().padLeft(2, '0')}',
                      style: LoclType.title.copyWith(fontSize: 15, color: LoclColors.hotPink, letterSpacing: 1.2)),
                  const SizedBox(height: 6),
                  Text(spot.name, style: LoclType.hero.copyWith(fontSize: 40, color: Colors.white, height: 1.0)),
                  const SizedBox(height: 8),
                  Text(_ListScreenState._kicker(spot).toUpperCase(),
                      style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: Colors.white.withValues(alpha: 0.85))),
                  if (entry?.hasNote == true) ...[
                    const SizedBox(height: 14),
                    IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Container(width: 3, decoration: BoxDecoration(color: LoclColors.hotPink, borderRadius: BorderRadius.circular(2))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(entry!.note!.trim(),
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                              style: LoclType.heading.copyWith(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white, height: 1.3)),
                        ),
                      ]),
                    ),
                  ],
                  if (entry?.mediaCredit != null) ...[
                    const SizedBox(height: 6),
                    MediaCredit(entry!.mediaCredit!),
                  ],
                  const SizedBox(height: 18),
                  LoclButton(
                    label: 'Zum Spot',
                    icon: DaleIcons.place,
                    expand: true,
                    variant: LoclButtonVariant.dark,
                    onPressed: () => LoclRoutes.spot(context, spot),
                  ),
                ]),
              ),
            ),
          ),
          if (index == 0 && count > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: bottom + 2,
              child: Opacity(
                opacity: (1 - o.abs() * 3).clamp(0.0, 1.0),
                child: Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white.withValues(alpha: 0.7), size: 22),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Langsamer Zoom (Ken Burns), solange die Seite aktiv ist.
/// Langsamer Zoom für Magazin-Seiten (Listen, Momente).
class SlowZoom extends StatefulWidget {
  const SlowZoom({super.key, required this.child, required this.active});
  final Widget child;
  final bool active;
  @override
  State<SlowZoom> createState() => SlowZoomState();
}

class SlowZoomState extends State<SlowZoom> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 9));

  @override
  void initState() {
    super.initState();
    if (widget.active && ListScreen.animate) _c.forward();
  }

  @override
  void didUpdateWidget(covariant SlowZoom old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && ListScreen.animate) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(scale: 1.04 + 0.1 * Curves.easeOut.transform(_c.value), child: child),
        child: widget.child,
      );
}

/// Platzhalter in Form einer Ort-Karte (Bild 4:3 + zwei Zeilen), damit beim
/// Laden nichts springt (Build 72).
class _SpotCardSkeleton extends StatelessWidget {
  const _SpotCardSkeleton();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), border: Border.all(color: LoclColors.line)),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(aspectRatio: 4 / 3, child: SkeletonBox(radius: 22)),
            SizedBox(height: 14),
            SkeletonBox(width: 170, height: 16, radius: 8),
            SizedBox(height: 8),
            SkeletonBox(width: 110, height: 11, radius: 6),
          ]),
        ),
      );
}
