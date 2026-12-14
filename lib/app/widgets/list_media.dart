import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:video_compress/video_compress.dart';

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
      return NetImage(widget.url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox());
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
/// Bildnachweis für frei lizenzierte Fotos (z. B. CC BY von Wikimedia):
/// nur ein kleines "i", der volle Nachweis erscheint beim Antippen.
class MediaCredit extends StatelessWidget {
  const MediaCredit(this.text, {super.key, this.light = false});
  final String text;
  final bool light;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true, label: 'Bildnachweis: $text', excludeSemantics: true,
        child: GestureDetector(
          onTap: () => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text('Bildnachweis: $text'), duration: const Duration(seconds: 4))),
          child: Container(
            width: 22, height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: light ? 0.25 : 0.4), shape: BoxShape.circle),
            child: const Icon(Icons.info_outline_rounded, size: 14, color: Colors.white),
          ),
        ),
      );
}

/// Grenzen für Uploads (App-seitig; der Server prüft Größe und Typ zusätzlich).
const kMaxImageBytes = 8 * 1024 * 1024;
const kMaxVideoBytes = 30 * 1024 * 1024;
const kMaxVideoSeconds = 30;
const kMaxNoteChars = 280;

bool _isVideoPath(String p) {
  final l = p.toLowerCase();
  return l.endsWith('.mp4') || l.endsWith('.mov') || l.endsWith('.m4v');
}

void _snack(BuildContext context, String text) {
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// Prüft eine gewählte Datei: Typ, Größe, Videolänge. Gibt eine
/// verständliche Fehlermeldung zurück oder null, wenn alles passt.
Future<String?> checkMediaFile(XFile f, List<int> bytes) async {
  final video = _isVideoPath(f.path);
  if (video) {
    if (bytes.length > kMaxVideoBytes) return 'Das Video ist zu groß (höchstens 30 MB).';
    try {
      final c = VideoPlayerController.file(File(f.path));
      await c.initialize();
      final secs = c.value.duration.inSeconds;
      await c.dispose();
      if (secs > kMaxVideoSeconds) return 'Video ist zu lang (max. $kMaxVideoSeconds Sekunden).';
    } catch (_) {
      return 'Dieses Video können wir nicht lesen.';
    }
  } else {
    final l = f.path.toLowerCase();
    if (!(l.endsWith('.jpg') || l.endsWith('.jpeg') || l.endsWith('.png') || l.endsWith('.heic') || l.endsWith('.webp'))) {
      return 'Nur Fotos (JPG, PNG, HEIC) oder Videos (MP4, MOV).';
    }
    if (bytes.length > kMaxImageBytes) return 'Das Foto ist zu groß (höchstens 8 MB).';
  }
  return null;
}

String _mimeFor(String path) {
  final l = path.toLowerCase();
  if (_isVideoPath(l)) return l.endsWith('.mov') ? 'video/quicktime' : 'video/mp4';
  if (l.endsWith('.png')) return 'image/png';
  if (l.endsWith('.heic')) return 'image/heic';
  if (l.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

/// Videos vor dem Hochladen auf 720p verkleinern (spart Speicher und Daten).
/// Klappt das nicht, bleibt es beim Original (Größe wird danach geprüft).
Future<XFile> shrinkVideo(XFile f) async {
  if (!_isVideoPath(f.path)) return f;
  try {
    final info = await VideoCompress.compressVideo(f.path, quality: VideoQuality.Res1280x720Quality, includeAudio: true);
    final path = info?.path;
    if (path != null && File(path).existsSync()) return XFile(path, mimeType: 'video/mp4');
  } catch (_) {}
  return f;
}

/// Mehrere Fotos und Videos aus der Mediathek wählen und hochladen
/// (höchstens [remaining]). Ungeeignete Dateien werden mit Hinweis übersprungen.
Future<List<MediaItem>> pickAndUploadMany(BuildContext context, {required int remaining}) async {
  if (remaining <= 0) {
    _snack(context, 'Maximal ${ListEntry.maxMedia} Fotos oder Videos pro Eintrag.');
    return const [];
  }
  final store = context.store;
  final files = await ImagePicker().pickMultipleMedia(maxWidth: 1600, imageQuality: 82, limit: remaining < 2 ? null : remaining);
  final out = <MediaItem>[];
  String? problem;
  if (files.any((f) => _isVideoPath(f.path)) && context.mounted) _snack(context, 'Video wird verkleinert …');
  for (final picked in files.take(remaining)) {
    final f = await shrinkVideo(picked);
    final bytes = await f.readAsBytes();
    final err = await checkMediaFile(f, bytes);
    if (err != null) {
      problem = err;
      continue;
    }
    final mime = _mimeFor(f.path);
    final url = await store.api.uploadListMedia(bytes, mime);
    out.add(MediaItem(url: url, type: mime.startsWith('video') ? 'video' : 'image'));
  }
  if (files.length > remaining) problem = 'Nur ${ListEntry.maxMedia} pro Eintrag, der Rest wurde nicht übernommen.';
  if (problem != null && context.mounted) _snack(context, problem);
  return out;
}

/// Ein einzelnes Foto (z. B. Titelbild) wählen und hochladen.
Future<(String, String)?> pickAndUploadListMedia(BuildContext context, {bool allowVideo = true}) async {
  final store = context.store;
  final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 82);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final err = await checkMediaFile(file, bytes);
  if (err != null) {
    if (context.mounted) _snack(context, err);
    return null;
  }
  final url = await store.api.uploadListMedia(bytes, _mimeFor(file.path));
  return (url, 'image');
}

/// Bento-Raster für die Medien eines Eintrags: 1 groß, 2 nebeneinander,
/// 3 = groß links + 2 rechts, ab 4 ein 2x2-Raster mit "+N".
class MediaBento extends StatelessWidget {
  const MediaBento({super.key, required this.items, this.height = 260});
  final List<MediaItem> items;
  final double height;

  Widget _tile(BuildContext context, int i, {String? more}) => GestureDetector(
        onTap: () => showMediaViewer(context, items, i),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(fit: StackFit.expand, children: [
            Container(color: Colors.black12),
            ListMedia(url: items[i].url, video: items[i].isVideo),
            if (items[i].isVideo)
              const Positioned(right: 8, top: 8, child: Icon(Icons.videocam_rounded, color: Colors.white, size: 18)),
            if (items[i].credit != null)
              Positioned(left: 8, bottom: 6, right: 8, child: Align(alignment: Alignment.centerLeft, child: MediaCredit(items[i].credit!))),
            if (more != null)
              Container(
                color: Colors.black.withValues(alpha: 0.45),
                alignment: Alignment.center,
                child: Text(more, style: LoclType.title.copyWith(color: Colors.white, fontSize: 26)),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const g = 6.0;
    final n = items.length;
    Widget body;
    if (n == 1) {
      body = _tile(context, 0);
    } else if (n == 2) {
      body = Row(children: [Expanded(child: _tile(context, 0)), const SizedBox(width: g), Expanded(child: _tile(context, 1))]);
    } else if (n == 3) {
      body = Row(children: [
        Expanded(flex: 3, child: _tile(context, 0)),
        const SizedBox(width: g),
        Expanded(flex: 2, child: Column(children: [Expanded(child: _tile(context, 1)), const SizedBox(height: g), Expanded(child: _tile(context, 2))])),
      ]);
    } else {
      body = Column(children: [
        Expanded(child: Row(children: [Expanded(child: _tile(context, 0)), const SizedBox(width: g), Expanded(child: _tile(context, 1))])),
        const SizedBox(height: g),
        Expanded(child: Row(children: [
          Expanded(child: _tile(context, 2)),
          const SizedBox(width: g),
          Expanded(child: _tile(context, 3, more: n > 4 ? '+${n - 4}' : null)),
        ])),
      ]);
    }
    return SizedBox(height: height, child: body);
  }
}

/// Vollbild zum Durchwischen aller Medien eines Eintrags (Videos mit Ton aus).
void showMediaViewer(BuildContext context, List<MediaItem> items, int start) {
  Navigator.of(context).push(PageRouteBuilder(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (_, __, ___) => _MediaViewer(items: items, start: start),
    transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  ));
}

class _MediaViewer extends StatefulWidget {
  const _MediaViewer({required this.items, required this.start});
  final List<MediaItem> items;
  final int start;
  @override
  State<_MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<_MediaViewer> {
  late final _pc = PageController(initialPage: widget.start);
  late int _i = widget.start;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          PageView.builder(
            controller: _pc,
            itemCount: widget.items.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => Center(
              child: widget.items[i].isVideo
                  ? AspectRatio(aspectRatio: 9 / 16, child: ListMedia(url: widget.items[i].url, video: true, play: i == _i))
                  : InteractiveViewer(child: NetImage(widget.items[i].url, fit: BoxFit.contain)),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Text('${_i + 1} / ${widget.items.length}', style: LoclType.textStrong.copyWith(color: Colors.white)),
                const Spacer(),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white), tooltip: 'Schließen'),
              ]),
            ),
          ),
        ]),
      );
}

/// Bearbeiten eines Listen-Eintrags: Text plus mehrere Fotos/Videos.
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
  late final List<MediaItem> _media = [...?_old?.media];
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final r = await pickAndUploadMany(context, remaining: ListEntry.maxMedia - _media.length);
      if (mounted) setState(() => _media.addAll(r));
    } catch (_) {
      _snack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await context.store.api.updateListEntry(widget.list.id, widget.spot.id, note: _note.text, media: _media);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _snack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = _media.length < ListEntry.maxMedia;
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
            maxLines: 6, minLines: 3, maxLength: kMaxNoteChars, keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(hintText: 'z. B. Bester Platz ist hinten im Hof, Zimtschnecke probieren', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('Fotos und Videos', style: LoclType.textStrong)),
            Text('${_media.length}/${ListEntry.maxMedia}', style: LoclType.meta),
          ]),
          const SizedBox(height: 2),
          Text('Videos bis $kMaxVideoSeconds Sekunden, Fotos bis 8 MB.', style: LoclType.meta.copyWith(fontSize: 12)),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            children: [
              for (var i = 0; i < _media.length; i++)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(fit: StackFit.expand, children: [
                    Container(color: Colors.black12),
                    ListMedia(url: _media[i].url, video: _media[i].isVideo),
                    Positioned(
                      right: 4, top: 4,
                      child: GestureDetector(
                        onTap: () => setState(() => _media.removeAt(i)),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                          child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ]),
                ),
              if (canAdd)
                GestureDetector(
                  onTap: _busy ? null : _pick,
                  child: Container(
                    decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(12)),
                    child: Center(
                      child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: LoclColors.pink))
                          : const Icon(Icons.add_photo_alternate_outlined, color: LoclColors.pink, size: 28),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          LoclButton(label: 'Speichern', expand: true, onPressed: _busy ? null : _save),
        ]),
      ),
    );
  }
}
