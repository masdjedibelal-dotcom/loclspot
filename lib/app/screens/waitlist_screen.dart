import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_design.dart';
import '../data/analytics.dart';
import '../data/push.dart';
import '../data/regions.dart';
import '../widgets/common.dart';
import '../widgets/invite.dart' show shareDaleLink;

/// Belal 15.12.: dale startet nur in München. Wer woanders ist, sieht statt
/// der App diesen Bildschirm: Hinweis, Warteliste für die eigene Stadt und
/// "München ansehen" (Vorschau, auch für die App-Prüfung).
/// Hier läuft keine einzige Google-Abfrage.
class WaitlistScreen extends StatefulWidget {
  const WaitlistScreen({super.key});

  @override
  State<WaitlistScreen> createState() => _WaitlistScreenState();
}

class _WaitlistScreenState extends State<WaitlistScreen> {
  static const _doneKey = 'dale_waitlist_city';
  final _city = TextEditingController();
  final _email = TextEditingController();
  bool _push = true;
  bool _saving = false;
  String? _joined;
  String? _error;

  @override
  void initState() {
    super.initState();
    Analytics.screen('waitlist');
    final d = context.getInheritedWidgetOfExactType<StoreScope>()?.store.device;
    if (d != null) _city.text = Regions.nearestCity(d.$1, d.$2) ?? '';
    SharedPreferences.getInstance().then((p) {
      final c = p.getString(_doneKey);
      if (c != null && mounted) setState(() => _joined = c);
    });
  }

  @override
  void dispose() {
    _city.dispose();
    _email.dispose();
    super.dispose();
  }

  bool get _emailOk {
    final e = _email.text.trim();
    return e.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e);
  }

  Future<void> _join() async {
    final city = _city.text.trim();
    if (city.length < 2 || !_emailOk || _saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final store = context.store;
    try {
      if (_push) {
        // Token kommt über PushService und wird mit dem Konto gespeichert.
        await PushService.start(store, () => context);
        await PushService.requestNow();
      }
      await store.joinWaitlist(city: city, email: _email.text, push: _push);
      Analytics.capture('waitlist_joined', {'city': city, 'push': _push, 'email': _email.text.trim().isNotEmpty});
      (await SharedPreferences.getInstance()).setString(_doneKey, city);
      HapticFeedback.mediumImpact();
      if (mounted) setState(() => _joined = city);
    } catch (e) {
      debugPrint('Warteliste: $e');
      if (mounted) setState(() => _error = 'Hat gerade nicht geklappt. Versuch es gleich nochmal.');
    }
    if (mounted) setState(() => _saving = false);
  }

  void _preview() {
    HapticFeedback.selectionClick();
    Analytics.capture('region_preview_started');
    context.store.setPreview(true);
  }

  @override
  Widget build(BuildContext context) {
    final region = Regions.preview.name;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: _joined != null ? _done(region) : _form(region),
        ),
      ),
    );
  }

  Widget _previewLink(String region) => Semantics(
        button: true,
        label: '$region ansehen',
        excludeSemantics: true,
        child: Pressable(
          onTap: _preview,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              Text('$region ansehen', style: LoclType.textStrong.copyWith(fontSize: 16)),
              const SizedBox(height: 2),
              Text('Vorschau, falls du bald hinkommst', style: LoclType.meta.copyWith(color: LoclColors.grey)),
            ]),
          ),
        ),
      );

  Widget _form(String region) => ListView(
        key: const ValueKey('form'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _FarAway(region: region),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 22),
              Text('dale ist noch nicht bei dir.', style: LoclType.title.copyWith(fontSize: 30, height: 1.1)),
              const SizedBox(height: 10),
              Text(
                'Wir starten in $region, Viertel für Viertel. Trag dich ein, dann sagen wir dir Bescheid, sobald dale in deine Stadt kommt.',
                style: LoclType.text.copyWith(color: LoclColors.grey, height: 1.45),
              ),
              const SizedBox(height: 22),
              TextField(
                controller: _city,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.addressCity],
                maxLength: 60,
                decoration: loclInput('Deine Stadt').copyWith(counterText: ''),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Expanded(child: Text('Per Mitteilung Bescheid geben', style: LoclType.textStrong.copyWith(fontSize: 15))),
                  Switch.adaptive(
                    value: _push,
                    activeTrackColor: LoclColors.pink,
                    onChanged: (v) => setState(() => _push = v),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                decoration: loclInput('E-Mail (optional)').copyWith(
                  errorText: _emailOk ? null : 'Das sieht nicht nach einer E-Mail aus',
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: LoclType.meta.copyWith(color: LoclColors.pink)),
              ],
              const SizedBox(height: 16),
              LoclButton(
                label: _saving ? 'Wird eingetragen …' : 'Auf die Warteliste',
                expand: true,
                onPressed: _city.text.trim().length >= 2 && _emailOk && !_saving ? _join : null,
              ),
              const SizedBox(height: 4),
              _previewLink(region),
            ]),
          ),
        ],
      );

  Widget _done(String region) => ListView(
        key: const ValueKey('done'),
        padding: const EdgeInsets.fromLTRB(26, 60, 26, 24),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.rotate(
              angle: 0.1,
              child: Container(
                width: 86,
                height: 86,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: LoclColors.mint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(30)),
                child: const DaleIcon(DaleIcons.check, size: 48),
              ),
            ),
          ),
          const SizedBox(height: 26),
          Text('Du stehst auf der Liste.', style: LoclType.title.copyWith(fontSize: 30, height: 1.1)),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Sobald dale in '),
              TextSpan(text: _joined, style: TextStyle(color: LoclColors.ink, fontWeight: FontWeight.w700)),
              const TextSpan(text: ' startet, sagen wir dir Bescheid. Je mehr Leute aus deiner Stadt dabei sind, desto früher kommen wir.'),
            ]),
            style: LoclType.text.copyWith(color: LoclColors.grey, height: 1.45),
          ),
          const SizedBox(height: 28),
          LoclButton(
            label: 'Freunde mitnehmen',
            icon: Icons.ios_share_rounded,
            variant: LoclButtonVariant.soft,
            expand: true,
            onPressed: () => shareDaleLink(context),
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              onPressed: () => setState(() => _joined = null),
              child: Text('Andere Stadt eintragen', style: LoclType.meta.copyWith(color: LoclColors.grey)),
            ),
          ),
          const SizedBox(height: 60),
          _previewLink(region),
        ],
      );
}

/// Kleine gezeichnete Karte: du (gestrichelt) und weiter weg der dale-Pin.
class _FarAway extends StatelessWidget {
  const _FarAway({required this.region});
  final String region;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          height: 230,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: RadialGradient(
              center: const Alignment(-0.4, -0.2),
              radius: 1.1,
              colors: [LoclColors.activitySoft.withValues(alpha: LoclColors.dark ? 0.15 : 1), LoclColors.cream],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            return Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _RoadsPainter(LoclColors.line))),
              Positioned(
                left: w * 0.25,
                top: 70,
                width: w * 0.42,
                height: 90,
                child: CustomPaint(painter: _DashPainter(LoclColors.pink)),
              ),
              Positioned(
                left: w * 0.62,
                top: 46,
                child: Transform.rotate(
                  angle: -0.14,
                  child: Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: LoclColors.card,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.25), blurRadius: 20, offset: const Offset(0, 6))],
                    ),
                    child: const DaleGlyph(size: 40),
                  ),
                ),
              ),
              Positioned(
                left: w * 0.6,
                top: 118,
                child: Text(region, style: LoclType.textStrong.copyWith(fontSize: 13, color: LoclColors.pink)),
              ),
              Positioned(
                left: w * 0.14,
                top: 136,
                child: Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: LoclColors.card,
                    shape: BoxShape.circle,
                    border: Border.all(color: LoclColors.grey.withValues(alpha: 0.45), width: 2.5),
                  ),
                  child: Text('Du', style: LoclType.meta.copyWith(fontWeight: FontWeight.w700, color: LoclColors.grey)),
                ),
              ),
            ]);
          }),
        ),
      );
}

class _RoadsPainter extends CustomPainter {
  _RoadsPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(Path()..moveTo(0, s.height * 0.24)..quadraticBezierTo(s.width * 0.35, s.height * 0.36, s.width, s.height * 0.16), p);
    canvas.drawPath(Path()..moveTo(0, s.height * 0.7)..quadraticBezierTo(s.width * 0.5, s.height * 0.56, s.width, s.height * 0.8), p);
    canvas.drawPath(Path()..moveTo(s.width * 0.25, 0)..quadraticBezierTo(s.width * 0.33, s.height * 0.5, s.width * 0.2, s.height), p);
    canvas.drawPath(Path()..moveTo(s.width * 0.72, 0)..quadraticBezierTo(s.width * 0.64, s.height * 0.5, s.width * 0.8, s.height), p);
  }

  @override
  bool shouldRepaint(_RoadsPainter old) => old.color != color;
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(0, s.height)
      ..quadraticBezierTo(s.width * 0.4, 0, s.width, s.height * 0.12);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 13) {
        canvas.drawPath(m.extractPath(d, d + 6), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Banner oben in der Vorschau: man ist gerade nicht im Gebiet.
class RegionPreviewBanner extends StatelessWidget {
  const RegionPreviewBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
        child: Material(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(18),
          elevation: 6,
          shadowColor: Colors.black38,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(children: [
              const DaleIcon(DaleIcons.place, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Vorschau ${Regions.preview.name} · du bist gerade woanders',
                  style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: () => store.setPreview(false),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: Text('Beenden', style: LoclType.meta.copyWith(color: const Color(0xFF111111), fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
