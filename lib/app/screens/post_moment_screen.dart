import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../widgets/auth_gate.dart';
import '../widgets/common.dart';

/// Kamera im Stil von Instagram: geht sofort auf, unten wechselt man
/// zwischen Foto und Video. Danach Vorschau mit Text und "Ort hinzufügen".
/// Momente gehen nur vor Ort (höchstens 200 m) und sind 24 Stunden sichtbar.
class PostMomentScreen extends StatefulWidget {
  const PostMomentScreen({super.key, this.preselected, this.autoOpen = true});
  final LoclSpot? preselected;

  /// Kamera direkt beim Öffnen starten (in Tests aus).
  final bool autoOpen;

  @override
  State<PostMomentScreen> createState() => _PostMomentScreenState();
}

class _PostMomentScreenState extends State<PostMomentScreen> {
  final _caption = TextEditingController();
  List<LoclSpot>? _here;
  LoclSpot? _spot;
  LoclEvent? _event;
  Uint8List? _bytes;
  String _ext = 'jpg';
  bool _video = false;
  bool _busy = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Momente zu posten.')) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    if (!mounted) return;
    _findSpots();
    if (widget.autoOpen) _capture();
  }

  Future<void> _findSpots() async {
    final store = context.store;
    setState(() => _problem = null);
    try {
      final here = await store.spotsHere();
      if (!mounted) return;
      setState(() {
        _here = here;
        _spot ??= here.where((s) => s.id == widget.preselected?.id).firstOrNull ?? here.firstOrNull;
        if (!store.hasLocation) _problem = 'Wir brauchen deinen Standort, um zu prüfen, ob du vor Ort bist.';
      });
    } catch (_) {
      if (mounted) setState(() => _problem = 'Standort oder Verbindung fehlt.');
    }
  }

  Future<void> _capture() async {
    final picker = ImagePicker();
    try {
      final file = _video
          ? await picker.pickVideo(source: ImageSource.camera, maxDuration: const Duration(seconds: 15))
          : await picker.pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 82);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      setState(() {
        _bytes = bytes;
        _ext = name.contains('.') ? name.split('.').last : (_video ? 'mp4' : 'jpg');
      });
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Die Kamera konnte nicht geöffnet werden.');
    }
  }

  Future<void> _pickPlace() async {
    final here = _here ?? const <LoclSpot>[];
    final store = context.store;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ort hinzufügen', style: LoclType.heading),
            const SizedBox(height: 4),
            Text('Momente gehen nur direkt vor Ort, höchstens 200 m entfernt.', style: LoclType.meta.copyWith(fontSize: 13)),
            const SizedBox(height: 12),
            if (_problem != null || here.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_problem ?? 'Hier in der Nähe ist gerade kein Spot.', style: LoclType.text.copyWith(fontSize: 15)),
              ),
            for (final s in here.take(6))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.place_rounded, color: _spot?.id == s.id ? LoclColors.pink : LoclColors.ink),
                title: Text(s.name, style: LoclType.textStrong),
                subtitle: Text('${s.categoryLabel} · ${s.distanceText}', style: LoclType.meta),
                trailing: _spot?.id == s.id ? Icon(Icons.check_rounded, color: LoclColors.pink) : null,
                onTap: () {
                  setState(() {
                    _spot = s;
                    _event = null;
                  });
                  Navigator.pop(c);
                },
              ),
            if (_spot != null)
              for (final e in store.events.where((e) => e.spotId == _spot!.id && e.isLive(store.now)))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.event_rounded, color: _event?.id == e.id ? LoclColors.pink : LoclColors.ink),
                  title: Text(e.title, style: LoclType.textStrong),
                  subtitle: Text('Event hier · läuft gerade', style: LoclType.meta),
                  onTap: () {
                    setState(() => _event = _event?.id == e.id ? null : e);
                    Navigator.pop(c);
                  },
                ),
            if (_problem != null || here.isEmpty)
              TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  _findSpots();
                },
                child: Text('Nochmal prüfen', style: LoclType.textStrong.copyWith(color: LoclColors.pink)),
              ),
          ]),
        ),
      ),
    );
  }

  Future<void> _post() async {
    final spot = _spot;
    final bytes = _bytes;
    if (bytes == null) return;
    if (spot == null) return _pickPlace();
    setState(() => _busy = true);
    try {
      await context.store.postMoment(
        spot: spot, eventId: _event?.id, bytes: bytes, isVideo: _video, extension: _ext, caption: _caption.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      showLoclSnack(context, 'Dein Moment ist 24 Stunden bei ${spot.name} zu sehen.');
    } catch (e) {
      if (!mounted) return;
      final msg = '$e'.contains('Nicht vor Ort')
          ? 'Du bist zu weit weg von ${spot.name}. Momente gehen nur vor Ort.'
          : 'Posten hat nicht geklappt. Versuch es nochmal.';
      showLoclSnack(context, msg);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final hasShot = _bytes != null;
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      resizeToAvoidBottomInset: true,
      body: Stack(fit: StackFit.expand, children: [
        // Vorschau oder leere Kamera-Fläche
        if (hasShot && !_video)
          Image.memory(_bytes!, fit: BoxFit.cover)
        else if (hasShot && _video)
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.play_circle_fill_rounded, size: 72, color: LoclColors.pureWhite),
              const SizedBox(height: 8),
              Text('Video bereit', style: LoclType.heading.copyWith(color: LoclColors.pureWhite)),
            ]),
          )
        else
          Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Text(
                _video ? 'Tipp unten, um ein Video bis 15 Sekunden aufzunehmen.' : 'Tipp unten, um ein Foto zu machen.',
                textAlign: TextAlign.center,
                style: LoclType.text.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.8)),
              ),
            ),
          ),
        if (hasShot)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [Color(0x66111111), Color(0x00111111), Color(0x00111111), Color(0xCC111111)],
                stops: [0, 0.2, 0.55, 1],
              ),
            ),
          ),
        // Oben: schließen bzw. neu aufnehmen
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8, left: 12, right: 12,
          child: Row(children: [
            RoundIconButton(icon: Icons.close_rounded, label: 'Schließen', glass: true, onPressed: () => Navigator.of(context).maybePop()),
            const Spacer(),
            if (hasShot)
              RoundIconButton(
                icon: Icons.refresh_rounded, label: 'Neu aufnehmen', glass: true,
                onPressed: () {
                  setState(() => _bytes = null);
                  _capture();
                },
              ),
          ]),
        ),
        // Unten: vor der Aufnahme Auslöser + Foto/Video, danach Text, Ort und Teilen
        Positioned(
          left: 16, right: 16, bottom: bottom + 16,
          child: hasShot ? _composer() : _shutterBar(),
        ),
      ]),
    );
  }

  Widget _shutterBar() => Column(mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          button: true, label: _video ? 'Video aufnehmen' : 'Foto machen', excludeSemantics: true,
          child: Pressable(
            onTap: _capture,
            child: Container(
              width: 78, height: 78,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: LoclColors.pureWhite, width: 5)),
              padding: const EdgeInsets.all(5),
              child: Container(decoration: BoxDecoration(shape: BoxShape.circle, color: _video ? LoclColors.pink : LoclColors.pureWhite)),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final v in [false, true])
            Semantics(
              button: true, selected: _video == v, label: v ? 'Video' : 'Foto', excludeSemantics: true,
              child: GestureDetector(
                onTap: () => setState(() => _video = v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Text(v ? 'VIDEO' : 'FOTO',
                      style: LoclType.label.copyWith(
                          color: _video == v ? LoclColors.pureWhite : LoclColors.pureWhite.withValues(alpha: 0.5), fontSize: 13)),
                ),
              ),
            ),
        ]),
      ]);

  Widget _composer() {
    final spot = _spot;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: _caption,
        maxLength: 200,
        maxLines: 3, minLines: 1,
        style: LoclType.textStrong.copyWith(color: LoclColors.pureWhite, fontSize: 17),
        decoration: InputDecoration(
          hintText: 'Schreib was dazu …',
          hintStyle: LoclType.textStrong.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.7), fontSize: 17),
          counterText: '',
          border: InputBorder.none,
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Flexible(
          child: Semantics(
            button: true, label: spot == null ? 'Ort hinzufügen' : 'Ort: ${spot.name}', excludeSemantics: true,
            child: GestureDetector(
              onTap: _pickPlace,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: LoclColors.pureWhite.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.place_rounded, size: 18, color: LoclColors.pureWhite),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      spot == null ? 'Ort hinzufügen' : [spot.name, if (_event != null) _event!.title].join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: LoclType.textStrong.copyWith(color: LoclColors.pureWhite, fontSize: 14),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        LoclButton(
          label: _busy ? 'Wird geteilt …' : 'Teilen',
          onPressed: _busy ? null : _post,
        ),
      ]),
      const SizedBox(height: 8),
      Text('Sichtbar für Leute in der Nähe, verschwindet nach 24 Stunden.',
          style: LoclType.meta.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.75), fontSize: 12)),
    ]);
  }
}
