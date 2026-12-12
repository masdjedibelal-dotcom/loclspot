import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../widgets/auth_gate.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';

/// Was der Kamera-Knopf macht: Frage an Leute vor Ort, Moment posten
/// oder ein Treffen starten.
enum CameraMode { question, moment, meetup }

/// Kamera aus der Tab-Leiste. Standard ist "Moment": nur mit der Kamera und
/// nur, wenn man an einem Spot ist (höchstens 200 m entfernt), sichtbar für
/// 24 Stunden. Oben wechselt man zu "Frage" oder "Treffen".
class PostMomentScreen extends StatefulWidget {
  const PostMomentScreen({super.key, this.preselected, this.mode = CameraMode.moment});
  final LoclSpot? preselected;
  final CameraMode mode;

  @override
  State<PostMomentScreen> createState() => _PostMomentScreenState();
}

class _PostMomentScreenState extends State<PostMomentScreen> {
  final _caption = TextEditingController();
  final _question = TextEditingController();
  late CameraMode _mode = widget.mode;
  LoclSpot? _target;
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
    _question.dispose();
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
        _target ??= widget.preselected ?? _spot;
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

  /// Spots für Frage und Treffen: erst die direkt vor Ort, dann die in der Nähe.
  List<LoclSpot> _targets() {
    final store = context.store;
    final seen = <String>{};
    return [
      if (widget.preselected != null) widget.preselected!,
      ...?_here,
      ...store.namedNearby,
    ].where((s) => seen.add(s.id)).take(8).toList();
  }

  Future<void> _ask() async {
    final spot = _target;
    final text = _question.text.trim();
    if (spot == null || text.length < 3) return;
    setState(() => _busy = true);
    try {
      await context.store.api.askQuestion(spot.id, text);
      if (!mounted) return;
      Navigator.of(context).pop();
      showLoclSnack(context, 'Gefragt. Wer gerade bei ${spot.name} ist, kann antworten.');
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _meet() async {
    final spot = _target;
    if (spot == null) return;
    final ok = await startMeetup(context, spot);
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2A2140),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(children: [
              RoundIconButton(icon: Icons.close_rounded, label: 'Schließen', glass: true, onPressed: () => Navigator.of(context).maybePop()),
              Expanded(child: Center(child: _ModeBar(mode: _mode, onChanged: (m) => setState(() => _mode = m)))),
              const SizedBox(width: 48),
            ]),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(_mode),
                child: switch (_mode) {
                  CameraMode.moment => _momentBody(context),
                  CameraMode.question => _otherBody(context, question: true),
                  CameraMode.meetup => _otherBody(context, question: false),
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _otherBody(BuildContext context, {required bool question}) {
    final targets = _targets();
    return ListView(padding: const EdgeInsets.all(12), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: question ? LoclColors.sky : LoclColors.mint, borderRadius: BorderRadius.circular(30)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(question ? Icons.help_outline_rounded : Icons.group_add_rounded, color: LoclColors.ink, size: 30),
          const SizedBox(height: 10),
          Text(question ? 'Frag die Leute vor Ort' : 'Wer kommt mit?', style: LoclType.heading.copyWith(color: LoclColors.ink)),
          const SizedBox(height: 4),
          Text(
            question
                ? 'Ist es voll? Gibt es noch Plätze draußen? Wer gerade dort ist, antwortet dir.'
                : 'Leute in der Nähe sehen dein Treffen und können zusagen. 3 Stunden nach Start ist es weg.',
            style: LoclType.text.copyWith(color: LoclColors.ink, fontSize: 14),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      Text(question ? 'FRAGE ZU' : 'TREFFEN BEI', style: LoclType.label.copyWith(color: LoclColors.sun)),
      const SizedBox(height: 8),
      if (targets.isEmpty)
        _Note(text: 'Wir finden gerade keine Spots in deiner Nähe.', action: 'Nochmal prüfen', onAction: _start)
      else
        for (final s in targets)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Choice(
              title: s.name, sub: '${s.categoryLabel} · ${s.distanceText} entfernt',
              selected: _target?.id == s.id,
              onTap: () => setState(() => _target = s),
            ),
          ),
      if (question) ...[
        const SizedBox(height: 8),
        TextField(
          controller: _question,
          maxLength: 200,
          onChanged: (_) => setState(() {}),
          style: TextStyle(color: LoclColors.white),
          decoration: InputDecoration(
            hintText: 'Deine Frage',
            hintStyle: TextStyle(color: LoclColors.white.withValues(alpha: 0.6)),
            counterText: '',
            filled: true,
            fillColor: LoclColors.white.withValues(alpha: 0.1),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          ),
        ),
      ],
      const SizedBox(height: 16),
      LoclButton(
        label: question ? (_busy ? 'Wird gesendet …' : 'Frage stellen') : 'Treffen starten',
        expand: true,
        onPressed: _target == null || _busy || (question && _question.text.trim().length < 3)
            ? null
            : (question ? _ask : _meet),
      ),
    ]);
  }

  Widget _momentBody(BuildContext context) {
    final store = context.store;
    final events = _spot == null ? <LoclEvent>[] : store.events.where((e) => e.spotId == _spot!.id && e.isLive(store.now)).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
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
            style: TextStyle(color: LoclColors.white),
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
            Icon(Icons.schedule_rounded, color: LoclColors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text('Sichtbar für Leute in der Nähe, verschwindet nach 24 Stunden.',
                style: LoclType.meta.copyWith(color: LoclColors.white.withValues(alpha: 0.85), fontSize: 13))),
          ]),
          const SizedBox(height: 16),
          LoclButton(
            label: _busy ? 'Wird gepostet …' : 'Moment posten', expand: true,
            onPressed: _busy || _bytes == null || _spot == null ? null : _post,
          ),
        ]);
  }
}

class _ModeBar extends StatelessWidget {
  const _ModeBar({required this.mode, required this.onChanged});
  final CameraMode mode;
  final ValueChanged<CameraMode> onChanged;
  static const _labels = {CameraMode.question: 'Frage', CameraMode.moment: 'Moment', CameraMode.meetup: 'Treffen'};
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final m in CameraMode.values)
            Semantics(
              button: true, selected: m == mode, label: _labels[m],
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => onChanged(m),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: m == mode ? LoclColors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(_labels[m]!,
                      style: LoclType.textStrong.copyWith(fontSize: 14, color: m == mode ? LoclColors.ink : LoclColors.white)),
                ),
              ),
            ),
        ]),
      );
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
