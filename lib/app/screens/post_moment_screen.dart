import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as imglib;
import 'package:image_picker/image_picker.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../widgets/auth_gate.dart';
import '../widgets/common.dart';

/// Zwei Filter, die zu einem Moment vor Ort passen (plus Original):
/// draußen am Abend (Golden Hour) und drinnen/nachts (Nacht).
const momentFilters = <(String, List<double>?)>[
  ('Original', null),
  // Warmes Abendlicht: mehr Rot/Gelb, weniger Blau, leicht aufgehellt.
  ('Golden Hour', [1.22, 0.10, 0, 0, 12, 0.06, 1.06, 0, 0, 6, 0, 0, 0.74, 0, -12, 0, 0, 0, 1, 0]),
  // Nacht/Bar: kühler, mehr Kontrast, leicht violett, satte Schwarztöne.
  ('Nacht', [1.18, 0, 0.10, 0, -30, 0, 1.08, 0.06, 0, -34, 0.08, 0.04, 1.38, 0, -18, 0, 0, 0, 1, 0]),
];

Uint8List _encodeJpg((Uint8List, int, int) a) => Uint8List.fromList(imglib.encodeJpg(
      imglib.Image.fromBytes(width: a.$2, height: a.$3, bytes: a.$1.buffer, numChannels: 4, order: imglib.ChannelOrder.rgba),
      quality: 86,
    ));

/// Kamera: geht sofort mit Live-Bild auf, unten Foto/Video, bei Fotos zwei
/// Filter und der Ort als Sticker im Bild. Danach Text und Teilen.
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
  CameraController? _cam;
  List<CameraDescription> _cams = const [];
  int _camIndex = 0;
  bool _camFailed = false;
  bool _recording = false;
  Timer? _recTimer;
  int _filter = 0;
  bool _sticker = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _start();
      _loadAudience();
    });
  }

  /// Hinweis unten passend zur Einstellung "Wer sieht deine Momente?".
  bool _friendsOnly = false;
  Future<void> _loadAudience() async {
    if (!context.store.signedIn) return;
    try {
      final s = await context.store.api.mySettings();
      if (mounted) setState(() => _friendsOnly = s.momentsFrom == 'friends');
    } catch (_) {}
  }

  @override
  void dispose() {
    _caption.dispose();
    _recTimer?.cancel();
    _cam?.dispose();
    super.dispose();
  }

  Future<void> _initCamera({int? index}) async {
    try {
      if (_cams.isEmpty) _cams = await availableCameras();
      if (_cams.isEmpty) throw StateError('keine Kamera');
      _camIndex = index ?? _cams.indexWhere((c) => c.lensDirection == CameraLensDirection.back).clamp(0, _cams.length - 1);
      // Erst die alte Kamera freigeben: iOS mag zwei offene Kameras nicht,
      // das machte den Wechsel zur Selfie-Kamera ruckelig.
      final old = _cam;
      if (old != null) {
        setState(() => _cam = null);
        await old.dispose();
      }
      final c = CameraController(_cams[_camIndex], ResolutionPreset.high, enableAudio: true);
      await c.initialize();
      // Hochformat fest: sonst kam die Selfie-Kamera nach dem Wechsel
      // gedreht bzw. auf dem Kopf an.
      await _fixOrientation(c);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _cam = c);
    } catch (_) {
      // Kein Live-Bild (z. B. Simulator): System-Kamera als Rückfall.
      if (!mounted) return;
      setState(() => _camFailed = true);
      _capture();
    }
  }

  bool _switching = false;

  /// Hochformat fest. Bei der Selfie-Kamera kam das Bild trotzdem um 90°
  /// gedreht an (Belal 13.12.): iOS setzt die Drehung erst, wenn die Kamera
  /// läuft. Darum kurz danach noch einmal lösen und neu festsetzen.
  Future<void> _fixOrientation(CameraController c) async {
    try {
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!c.value.isInitialized) return;
      await c.unlockCaptureOrientation();
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } catch (_) {}
  }

  /// Vorne/hinten wechseln (nicht durch alle Rück-Objektive schalten).
  Future<void> _flipCamera() async {
    if (_cams.length < 2 || _switching || _recording) return;
    final cur = _cams[_camIndex].lensDirection;
    final want = cur == CameraLensDirection.front ? CameraLensDirection.back : CameraLensDirection.front;
    final i = _cams.indexWhere((c) => c.lensDirection == want);
    if (i < 0) return;
    setState(() => _switching = true);
    final c = _cam;
    if (c != null && c.value.isInitialized) {
      // Gleiche Sitzung, nur die Linse tauschen (stabiler als neu aufbauen).
      try {
        await c.setDescription(_cams[i]);
        _camIndex = i;
        await _fixOrientation(c);
      } catch (_) {
        await _initCamera(index: i);
      }
    } else {
      await _initCamera(index: i);
    }
    if (mounted) setState(() => _switching = false);
  }

  Future<void> _shoot() async {
    if (_switching) return;
    final c = _cam;
    if (c == null || !c.value.isInitialized) return _capture();
    try {
      if (_video) {
        if (_recording) {
          await _stopVideo();
          return;
        }
        await c.startVideoRecording();
        setState(() => _recording = true);
        _recTimer = Timer(const Duration(seconds: 15), _stopVideo);
        return;
      }
      final file = await c.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _ext = 'jpg';
      });
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Die Aufnahme hat nicht geklappt.');
    }
  }

  Future<void> _stopVideo() async {
    _recTimer?.cancel();
    final c = _cam;
    if (c == null || !_recording) return;
    try {
      final file = await c.stopVideoRecording();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final name = file.name.toLowerCase();
      setState(() {
        _recording = false;
        _bytes = bytes;
        _ext = name.contains('.') ? name.split('.').last : 'mp4';
      });
    } catch (_) {
      if (mounted) setState(() => _recording = false);
    }
  }

  /// Filter und Orts-Sticker fest ins Foto rechnen, als JPEG.
  Future<Uint8List> _bake(Uint8List src) async {
    final matrix = momentFilters[_filter].$2;
    final spot = _spot;
    if (matrix == null && (!_sticker || spot == null)) return src;
    final codec = await ui.instantiateImageCodec(src);
    final image = (await codec.getNextFrame()).image;
    final w = image.width.toDouble(), h = image.height.toDouble();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final paint = Paint()..filterQuality = FilterQuality.high;
    if (matrix != null) paint.colorFilter = ColorFilter.matrix(matrix);
    canvas.drawImage(image, Offset.zero, paint);
    if (_sticker && spot != null) {
      final k = w / 390;
      final tp = TextPainter(
        text: TextSpan(text: spot.name, style: TextStyle(fontSize: 15 * k, fontWeight: FontWeight.w800, color: const Color(0xFF111111))),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: w * 0.7);
      final ph = 34 * k;
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(18 * k, h * 0.6, tp.width + 46 * k, ph), Radius.circular(ph / 2));
      canvas.drawRRect(
          r.shift(Offset(0, 2 * k)),
          Paint()
            ..color = const Color(0x40000000)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * k));
      canvas.drawRRect(r, Paint()..color = const Color(0xFFFFFFFF));
      final pin = Offset(r.left + 17 * k, r.center.dy);
      canvas.drawCircle(pin, 7 * k, Paint()..color = LoclColors.pink);
      canvas.drawCircle(pin, 2.6 * k, Paint()..color = const Color(0xFFFFFFFF));
      tp.paint(canvas, Offset(r.left + 32 * k, r.center.dy - tp.height / 2));
    }
    final out = await rec.endRecording().toImage(image.width, image.height);
    final raw = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
    return compute(_encodeJpg, (raw!.buffer.asUint8List(), image.width, image.height));
  }

  Future<void> _start() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um Momente zu posten.')) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    if (!mounted) return;
    _findSpots();
    if (widget.autoOpen) _initCamera();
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
      if (bytes.length > 50 * 1024 * 1024) {
        if (mounted) showLoclSnack(context, 'Die Aufnahme ist zu groß (max. 50 MB).');
        return;
      }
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
            Text('Spot wählen', style: LoclType.heading),
            const SizedBox(height: 4),
            Text('Momente gehen nur direkt vor Ort, höchstens 200 m entfernt.', style: LoclType.meta.copyWith(fontSize: 13)),
            const SizedBox(height: 12),
            if (_problem != null || here.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_problem ?? 'Kein Spot in 200 m. Momente gehen nur an einem Spot.', style: LoclType.text.copyWith(fontSize: 15)),
              ),
            for (final s in here.take(5))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: DaleIcon(DaleIcons.place, color: _spot?.id == s.id ? LoclColors.pink : LoclColors.ink),
                title: Text(s.name, style: LoclType.textStrong),
                subtitle: Text('${s.categoryLabel} · ${s.distanceText}', style: LoclType.meta),
                trailing: _spot?.id == s.id && _sticker ? Icon(Icons.check_rounded, color: LoclColors.pink) : null,
                onTap: () {
                  setState(() {
                    _spot = s;
                    _sticker = true;
                    _event = null;
                  });
                  Navigator.pop(c);
                },
              ),
            if (_spot != null && !_video)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_sticker ? Icons.hide_image_outlined : Icons.image_outlined, color: LoclColors.ink),
                title: Text(_sticker ? 'Ort nicht im Bild zeigen' : 'Ort im Bild zeigen', style: LoclType.textStrong),
                onTap: () {
                  setState(() => _sticker = !_sticker);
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
    final raw = _bytes;
    if (raw == null) return;
    if (spot == null) return _pickPlace();
    setState(() => _busy = true);
    try {
      final bytes = _video ? raw : await _bake(raw);
      if (!mounted) return;
      if (!_video) _ext = 'jpg';
      await context.store.postMoment(
        spot: spot,
        eventId: _event?.id,
        bytes: bytes,
        isVideo: _video,
        extension: _ext,
        caption: _caption.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      showLoclSnack(context, 'Dein Moment ist 24 Stunden bei ${spot.name} zu sehen.');
    } catch (e) {
      if (!mounted) return;
      final msg = '$e'.contains('Nicht vor Ort')
          ? (spot.distanceKm != null
              ? 'Du bist ${(spot.distanceKm! * 1000).round()} m von ${spot.name} weg. Momente gehen nur direkt am Spot.'
              : 'Du bist zu weit weg von ${spot.name}. Momente gehen nur direkt am Spot.')
          : 'Das hat nicht geklappt. Versuch es gleich nochmal.';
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
        // Live-Kamera, Vorschau oder leere Fläche
        if (hasShot && !_video)
          _filtered(Image.memory(_bytes!, fit: BoxFit.cover))
        else if (hasShot && _video)
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.play_circle_fill_rounded, size: 72, color: LoclColors.pureWhite),
              const SizedBox(height: 8),
              Text('Video bereit', style: LoclType.heading.copyWith(color: LoclColors.pureWhite)),
            ]),
          )
        else if (_cam != null && _cam!.value.isInitialized)
          ClipRect(
            child: _filtered(FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _cam!.value.previewSize?.height ?? 720,
                height: _cam!.value.previewSize?.width ?? 1280,
                child: CameraPreview(_cam!),
              ),
            )),
          )
        else
          Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Text(
                !_camFailed && widget.autoOpen
                    ? 'Kamera startet …'
                    : _video
                        ? 'Tipp unten, um ein Video bis 15 Sekunden aufzunehmen.'
                        : 'Tipp unten, um ein Foto zu machen.',
                textAlign: TextAlign.center,
                style: LoclType.text.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.8)),
              ),
            ),
          ),
        if (hasShot)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66111111), Color(0x00111111), Color(0x00111111), Color(0xCC111111)],
                stops: [0, 0.2, 0.55, 1],
              ),
            ),
          ),
        // Ort als Sticker im Bild (nur Fotos), antippen blendet ihn aus
        if (!_video && _spot != null)
          Positioned(
            left: 18,
            top: MediaQuery.sizeOf(context).height * 0.6,
            child: Semantics(
              button: true,
              label: _sticker ? 'Ort im Bild ausblenden' : 'Ort im Bild zeigen',
              excludeSemantics: true,
              child: GestureDetector(
                // Antippen: Ort wählen (bis zu 5 in der Nähe) oder ausblenden.
                onTap: _pickPlace,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: _sticker ? 1 : 0.45,
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _sticker ? LoclColors.pureWhite : LoclColors.pureWhite.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(17),
                      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(_sticker ? DaleIcons.place : Icons.add_location_alt_outlined, size: 18, color: _sticker ? LoclColors.pink : LoclColors.pureWhite),
                      const SizedBox(width: 5),
                      Text(_sticker ? _spot!.name : 'Ort im Bild',
                          style: LoclType.textStrong.copyWith(fontSize: 15, color: _sticker ? const Color(0xFF111111) : LoclColors.pureWhite)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        // Oben: schließen bzw. neu aufnehmen
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 12,
          right: 12,
          child: Row(children: [
            RoundIconButton(icon: Icons.close_rounded, label: 'Schließen', glass: true, onPressed: () => Navigator.of(context).maybePop()),
            const Spacer(),
            if (!hasShot && _cams.length > 1 && !_recording)
              RoundIconButton(
                icon: Icons.cameraswitch_outlined,
                label: 'Kamera wechseln',
                glass: true,
                onPressed: _switching ? null : _flipCamera,
              ),
            if (hasShot)
              RoundIconButton(
                icon: Icons.refresh_rounded,
                label: 'Neu aufnehmen',
                glass: true,
                onPressed: () {
                  setState(() => _bytes = null);
                  if (_cam == null && !_switching) _capture();
                },
              ),
          ]),
        ),
        // Unten: vor der Aufnahme Auslöser + Foto/Video, danach Text, Ort und Teilen
        Positioned(
          left: 16,
          right: 16,
          bottom: bottom + 16,
          child: hasShot ? _composer() : _shutterBar(),
        ),
      ]),
    );
  }

  Widget _filtered(Widget child) {
    final m = momentFilters[_filter].$2;
    return m == null || _video ? child : ColorFiltered(colorFilter: ColorFilter.matrix(m), child: child);
  }

  Widget _shutterBar() => Column(mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          button: true,
          label: _video ? (_recording ? 'Aufnahme stoppen' : 'Video aufnehmen') : 'Foto machen',
          excludeSemantics: true,
          child: Pressable(
            onTap: _shoot,
            child: Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: LoclColors.pureWhite, width: 5)),
              padding: EdgeInsets.all(_recording ? 20 : 5),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  shape: _recording ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: _recording ? BorderRadius.circular(6) : null,
                  color: _video ? const Color(0xFFE5484D) : LoclColors.pureWhite,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final v in [false, true])
            Semantics(
              button: true,
              selected: _video == v,
              label: v ? 'Video' : 'Foto',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: _recording ? null : () => setState(() => _video = v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Text(v ? 'VIDEO' : 'FOTO',
                      style: LoclType.label.copyWith(color: _video == v ? LoclColors.pureWhite : LoclColors.pureWhite.withValues(alpha: 0.5), fontSize: 13)),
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
        maxLines: 4,
        minLines: 1,
        keyboardType: TextInputType.multiline,
        style: LoclType.textStrong.copyWith(color: LoclColors.pureWhite, fontSize: 17),
        decoration: InputDecoration(
          hintText: 'Schreib was dazu …',
          hintStyle: LoclType.textStrong.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.7), fontSize: 17),
          counterStyle: LoclType.meta.copyWith(fontSize: 11, color: LoclColors.pureWhite.withValues(alpha: 0.7)),
          border: InputBorder.none,
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Flexible(
          child: Semantics(
            button: true,
            label: spot == null ? 'Spot wählen' : 'Spot: ${spot.name}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: _pickPlace,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: LoclColors.pureWhite.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  DaleIcon(DaleIcons.place, size: 18, color: LoclColors.pureWhite),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      spot == null ? 'Spot wählen' : [spot.name, if (_event != null) _event!.title].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
      Text(_friendsOnly ? 'Nur für Freunde, 24 Stunden lang.' : 'Sichtbar in der Nähe, 24 Stunden lang.', style: LoclType.meta.copyWith(color: LoclColors.pureWhite.withValues(alpha: 0.75), fontSize: 12)),
    ]);
  }
}
