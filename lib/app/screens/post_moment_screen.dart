import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../widgets/auth_gate.dart';
import '../widgets/common.dart';

/// Moment posten: nur mit der Kamera und nur, wenn man an einem Spot ist
/// (höchstens 200 m entfernt). Sichtbar für 24 Stunden.
class PostMomentScreen extends StatefulWidget {
  const PostMomentScreen({super.key, this.preselected});
  final LoclSpot? preselected;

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
  bool _isVideo = false;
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
    final store = context.store;
    setState(() => _problem = null);
    try {
      final here = await store.spotsHere();
      if (!mounted) return;
      setState(() {
        _here = here;
        _spot = here.where((s) => s.id == widget.preselected?.id).firstOrNull ?? here.firstOrNull;
        if (!store.hasLocation) _problem = 'Wir brauchen deinen Standort, um zu prüfen, ob du vor Ort bist.';
      });
    } catch (_) {
      if (mounted) setState(() => _problem = 'Standort oder Verbindung fehlt.');
    }
  }

  Future<void> _capture(bool video) async {
    final picker = ImagePicker();
    try {
      final file = video
          ? await picker.pickVideo(source: ImageSource.camera, maxDuration: const Duration(seconds: 15))
          : await picker.pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 82);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      setState(() {
        _bytes = bytes;
        _isVideo = video;
        _ext = name.contains('.') ? name.split('.').last : (video ? 'mp4' : 'jpg');
      });
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Die Kamera konnte nicht geöffnet werden.');
    }
  }

  Future<void> _post() async {
    final spot = _spot;
    final bytes = _bytes;
    if (spot == null || bytes == null) return;
    setState(() => _busy = true);
    try {
      await context.store.postMoment(
        spot: spot, eventId: _event?.id, bytes: bytes, isVideo: _isVideo, extension: _ext, caption: _caption.text,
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
    final store = context.store;
    final events = _spot == null ? <LoclEvent>[] : store.events.where((e) => e.spotId == _spot!.id && e.isLive(store.now)).toList();
    return Scaffold(
      backgroundColor: const Color(0xFF2A2140),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Container(
            height: 380,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: LoclColors.sun, borderRadius: BorderRadius.circular(30)),
            child: Stack(fit: StackFit.expand, children: [
              if (_bytes != null && !_isVideo) Image.memory(_bytes!, fit: BoxFit.cover),
              if (_bytes != null && _isVideo)
                Center(child: Text('Video bereit', style: LoclType.heading.copyWith(color: LoclColors.ink))),
              Positioned(
                left: 12, right: 12, top: 12,
                child: Row(children: [
                  RoundIconButton(icon: Icons.close_rounded, label: 'Schließen', glass: true, onPressed: () => Navigator.of(context).maybePop()),
                  const Spacer(),
                  if (_spot != null)
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(999)),
                      child: Row(children: [
                        const Icon(Icons.check_rounded, color: LoclColors.mint, size: 18),
                        const SizedBox(width: 6),
                        Text('Du bist vor Ort', style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                ]),
              ),
              Positioned(
                left: 0, right: 0, bottom: 18,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _CamButton(label: 'Foto', icon: Icons.photo_camera_rounded, onTap: _spot == null ? null : () => _capture(false)),
                  const SizedBox(width: 18),
                  _CamButton(label: 'Video 15 s', icon: Icons.videocam_rounded, onTap: _spot == null ? null : () => _capture(true)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Text('POSTEN ZU', style: LoclType.label.copyWith(color: LoclColors.sun)),
          const SizedBox(height: 8),
          if (_here == null && _problem == null)
            const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(color: LoclColors.sun)))
          else if (_problem != null)
            _Note(text: _problem!, action: 'Nochmal prüfen', onAction: _start)
          else if (_here!.isEmpty)
            _Note(
              text: 'Hier in der Nähe (200 m) ist gerade kein Spot. Momente gehen nur direkt an einem Ort.',
              action: 'Nochmal prüfen', onAction: _start,
            )
          else
            for (final s in _here!.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _Choice(
                  title: s.name, sub: '${s.categoryLabel} · ${s.distanceText} entfernt',
                  selected: _spot?.id == s.id,
                  onTap: () => setState(() {
                    _spot = s;
                    _event = null;
                  }),
                ),
              ),
          for (final e in events)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Choice(
                title: e.title, sub: 'Event hier · läuft gerade', icon: Icons.event_rounded,
                selected: _event?.id == e.id,
                onTap: () => setState(() => _event = _event?.id == e.id ? null : e),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _caption,
            maxLength: 200,
            style: const TextStyle(color: LoclColors.white),
            decoration: InputDecoration(
              hintText: 'Was ist gerade los? (optional)',
              hintStyle: TextStyle(color: LoclColors.white.withValues(alpha: 0.6)),
              counterText: '',
              filled: true,
              fillColor: LoclColors.white.withValues(alpha: 0.1),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.schedule_rounded, color: LoclColors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text('Sichtbar für Leute in der Nähe, verschwindet nach 24 Stunden.',
                style: LoclType.meta.copyWith(color: LoclColors.white.withValues(alpha: 0.85), fontSize: 13))),
          ]),
          const SizedBox(height: 16),
          LoclButton(
            label: _busy ? 'Wird gepostet …' : 'Moment posten', expand: true,
            onPressed: _busy || _bytes == null || _spot == null ? null : _post,
          ),
        ]),
      ),
    );
  }
}

class _CamButton extends StatelessWidget {
  const _CamButton({required this.label, required this.icon, this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true, label: label, enabled: onTap != null, excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.4 : 1,
            child: Column(children: [
              Container(
                width: 72, height: 72,
                decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 5)),
                child: Icon(icon, color: LoclColors.white, size: 28),
              ),
              const SizedBox(height: 6),
              Text(label, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.title, required this.sub, required this.selected, required this.onTap, this.icon = Icons.place_outlined});
  final String title;
  final String sub;
  final bool selected;
  final VoidCallback onTap;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected, button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? LoclColors.ink : LoclColors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: LoclColors.white.withValues(alpha: 0.25), width: 1.5),
            ),
            child: Row(children: [
              Icon(icon, color: LoclColors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: LoclType.textStrong.copyWith(color: LoclColors.white)),
                  Text(sub, style: LoclType.meta.copyWith(color: LoclColors.white.withValues(alpha: 0.75))),
                ]),
              ),
              if (selected) const Icon(Icons.check_circle_rounded, color: LoclColors.mint),
            ]),
          ),
        ),
      );
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.action, required this.onAction});
  final String text;
  final String action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: LoclType.text.copyWith(color: LoclColors.white, fontSize: 14)),
          const SizedBox(height: 10),
          LoclButton(label: action, height: 42, variant: LoclButtonVariant.soft, onPressed: onAction),
        ]),
      );
}
