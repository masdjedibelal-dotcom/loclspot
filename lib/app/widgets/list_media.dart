import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../design/locl_design.dart';
import '../data/models.dart';
import 'common.dart';

/// Foto oder stummes Schleifen-Video eines Listen-Eintrags.
class ListMedia extends StatefulWidget {
  const ListMedia({super.key, required this.url, this.video = false, this.play = true});
  final String url;
  final bool video;
  final bool play;

  @override
  State<ListMedia> createState() => _ListMediaState();
}

class _ListMediaState extends State<ListMedia> {
  VideoPlayerController? _c;

  @override
  void initState() {
    super.initState();
    if (widget.video) _init();
  }

  @override
  void didUpdateWidget(ListMedia old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _c?.dispose();
      _c = null;
      if (widget.video) _init();
    } else if (_c != null && _c!.value.isInitialized) {
      widget.play ? _c!.play() : _c!.pause();
    }
  }

  Future<void> _init() async {
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _c = c;
    try {
      await c.initialize();
      await c.setVolume(0);
      await c.setLooping(true);
      if (widget.play) await c.play();
      if (mounted && _c == c) setState(() {});
    } catch (_) {}
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.video) {
      return Image.network(widget.url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox());
    }
    final c = _c;
    if (c == null || !c.value.isInitialized) {
      return const Center(child: Icon(Icons.play_circle_outline_rounded, color: Colors.white70, size: 40));
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
    );
  }
}

/// Kleine Quellenangabe für freie Fotos/Videos.
class MediaCredit extends StatelessWidget {
  const MediaCredit(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(6)),
        child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: Colors.white, fontSize: 10)),
      );
}

/// Wählt ein Foto (oder Video) aus der Mediathek und lädt es hoch.
/// Gibt (url, type) zurück oder null.
Future<(String, String)?> pickAndUploadListMedia(BuildContext context, {bool allowVideo = true}) async {
  final store = context.store;
  final picker = ImagePicker();
  var video = false;
  if (allowVideo) {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_outlined), title: const Text('Foto wählen'), onTap: () => Navigator.pop(ctx, 'image')),
          ListTile(leading: const Icon(Icons.videocam_outlined), title: const Text('Video wählen (max. 20 s)'), onTap: () => Navigator.pop(ctx, 'video')),
        ]),
      ),
    );
    if (choice == null) return null;
    video = choice == 'video';
  }
  final file = video
      ? await picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 20))
      : await picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 82);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.length > 25 * 1024 * 1024) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Die Datei ist zu groß (max. 25 MB).')));
    return null;
  }
  final mime = video ? 'video/mp4' : (file.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
  final url = await store.api.uploadListMedia(bytes, mime);
  return (url, video ? 'video' : 'image');
}

/// Bearbeiten eines Listen-Eintrags: Text plus Foto oder Video.
Future<bool> editListEntry(BuildContext context, LoclList list, LoclSpot spot) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: LoclColors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _EntrySheet(list: list, spot: spot),
  );
  return saved == true;
}

class _EntrySheet extends StatefulWidget {
  const _EntrySheet({required this.list, required this.spot});
  final LoclList list;
  final LoclSpot spot;
  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  late final ListEntry? _old = widget.list.entries[widget.spot.id];
  late final _note = TextEditingController(text: _old?.note ?? '');
  String? _url;
  String? _type;
  bool _clear = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _url = _old?.mediaUrl;
    _type = _old?.mediaType;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final r = await pickAndUploadListMedia(context);
      if (r != null) setState(() {
        _url = r.$1;
        _type = r.$2;
        _clear = false;
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Hochladen hat nicht geklappt.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final changedMedia = _url != _old?.mediaUrl;
    try {
      await context.store.api.updateListEntry(
        widget.list.id, widget.spot.id,
        note: _note.text,
        mediaUrl: changedMedia && !_clear ? _url : null,
        mediaType: changedMedia && !_clear ? _type : null,
        clearMedia: _clear,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Speichern hat nicht geklappt.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasMedia = _url != null && !_clear;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(widget.spot.name, style: LoclType.title.copyWith(fontSize: 22), maxLines: 1, overflow: TextOverflow.ellipsis)),
            IconButton(tooltip: 'Schließen', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
          ]),
          const SizedBox(height: 8),
          Text('Was magst du hier?', style: LoclType.textStrong),
          const SizedBox(height: 6),
          TextField(
            controller: _note,
            maxLines: 4, minLines: 2, maxLength: 400,
            decoration: const InputDecoration(hintText: 'z. B. Bester Platz ist hinten im Hof, Zimtschnecke probieren', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Text('Foto oder Video', style: LoclType.textStrong),
          const SizedBox(height: 6),
          if (hasMedia)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: Stack(fit: StackFit.expand, children: [
                  ListMedia(url: _url!, video: _type == 'video'),
                  Positioned(
                    right: 6, top: 6,
                    child: RoundIconButton(icon: Icons.delete_outline_rounded, label: 'Entfernen', glass: true, onPressed: () => setState(() => _clear = true)),
                  ),
                ]),
              ),
            )
          else
            LoclButton(label: _busy ? 'Lädt …' : 'Foto oder Video hinzufügen', icon: Icons.add_photo_alternate_outlined, variant: LoclButtonVariant.soft, onPressed: _busy ? null : _pick),
          const SizedBox(height: 16),
          LoclButton(label: 'Speichern', expand: true, onPressed: _busy ? null : _save),
        ]),
      ),
    );
  }
}
