import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/common.dart';
import 'package:share_plus/share_plus.dart';

/// KI-Tripplan: Wunsch eingeben, Zeitleiste mit Stopps bekommen.
class TripScreen extends StatefulWidget {
  const TripScreen({super.key, this.prompt});
  final String? prompt;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  late final _prompt = TextEditingController(text: widget.prompt ?? 'Entspannter Tag mit Kaffee, Natur und abends Drinks. Nicht zu teuer.');
  bool _busy = false;
  TripPlan? _plan;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_prompt.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final plan = await context.store.planTrip(_prompt.text.trim());
    if (mounted) setState(() { _plan = plan; _busy = false; });
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
              Row(children: [
                const BackButtonRound(),
                const SizedBox(width: 10),
                Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: LoclColors.violet, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.auto_awesome_rounded, size: 16, color: LoclColors.white),
                    const SizedBox(width: 6),
                    Text('Tag planen', style: LoclType.textStrong.copyWith(fontSize: 13, color: LoclColors.white)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              Text(plan?.title ?? 'Dein Tag', style: LoclType.title.copyWith(fontSize: 36)),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 300),
                  padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                  decoration: BoxDecoration(
                    color: LoclColors.ink,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(22), topRight: Radius.circular(22),
                      bottomLeft: Radius.circular(22), bottomRight: Radius.circular(6)),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _prompt,
                        inputFormatters: [LengthLimitingTextInputFormatter(300)],
                        maxLines: 3, minLines: 1,
                        style: LoclType.textStrong.copyWith(color: LoclColors.white, fontWeight: FontWeight.w600, fontSize: 14),
                        decoration: const InputDecoration.collapsed(hintText: 'Worauf hast du Lust?'),
                        onSubmitted: (_) => _run(),
                      ),
                    ),
                    RoundIconButton(icon: Icons.arrow_upward_rounded, label: 'Plan erstellen',
                        background: LoclColors.pink, foreground: LoclColors.white, onPressed: _busy ? null : _run),
                  ]),
                ),
              ),
              const SizedBox(height: 18),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator(color: LoclColors.violet)),
                )
              else if (plan != null)
                for (var i = 0; i < plan.stops.length; i++) _stop(context, plan.stops[i], i == plan.stops.length - 1),
            ]),
          ),
          if (plan != null && plan.stops.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(children: [
                Expanded(
                  child: LoclButton(
                    label: 'Als Liste speichern', expand: true,
                    onPressed: () async {
                      if (!await ensureSignedIn(context, reason: 'Melde dich an, um Listen zu speichern.')) return;
                      if (!context.mounted) return;
                      try {
                        final l = await context.store.saveTripAsList(plan);
                        if (context.mounted) LoclRoutes.list(context, l);
                      } catch (_) {
                        if (context.mounted) showLoclSnack(context, 'Speichern hat nicht geklappt.');
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                LoclButton(label: 'Teilen', variant: LoclButtonVariant.soft,
                    onPressed: () => SharePlus.instance.share(ShareParams(
                        text: '${plan.title}\n${plan.stops.map((s) => '${s.time} ${s.title}').join('\n')}'))),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _stop(BuildContext context, TripStop s, bool last) {
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 48,
          child: Column(children: [
            Container(
              width: 48, height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: s.mood.color, borderRadius: BorderRadius.circular(16)),
              child: Text(s.time, style: LoclType.meta.copyWith(fontWeight: FontWeight.w800, color: s.mood.onColor)),
            ),
            if (!last) Expanded(child: Container(width: 3, color: const Color(0xFFE9E2F2))),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: SoftCard(
              radius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onTap: context.store.spot(s.spotId ?? '') == null ? null : () => LoclRoutes.spot(context, context.store.spot(s.spotId!)!),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.kind.toUpperCase(), style: LoclType.meta.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(s.title, style: LoclType.card.copyWith(fontSize: 17)),
                if (s.note.isNotEmpty) Text(s.note, style: LoclType.meta),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
