import 'dart:async';
import 'package:flutter/material.dart';
import 'common.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import 'cards.dart';

/// Live-Fenster: die Momente an einem Spot laufen wie ein Blick durchs
/// Fenster hintereinander ab. Nur wer vor Ort war, konnte sie posten.
class LiveWindow extends StatefulWidget {
  const LiveWindow({super.key, required this.spot, required this.moments, required this.now, this.onTap});
  final LoclSpot spot;
  final List<LoclMoment> moments;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  State<LiveWindow> createState() => _LiveWindowState();
}

class _LiveWindowState extends State<LiveWindow> {
  final _page = PageController();
  Timer? _timer;
  int _i = 0;

  List<LoclMoment> get _list {
    final l = [...widget.moments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      final n = _list.length;
      if (n < 2 || !_page.hasClients || !mounted || isCovered(context)) return;
      _page.animateToPage((_i + 1) % n, duration: const Duration(milliseconds: 450), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  String _ago(DateTime t) {
    final m = widget.now.difference(t).inMinutes;
    if (m < 1) return 'gerade eben';
    if (m < 60) return 'vor $m Min';
    return 'vor ${m ~/ 60} Std';
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list.isEmpty) return const SizedBox.shrink();
    final fresh = widget.now.difference(list.first.createdAt).inMinutes <= 120;
    return GestureDetector(
      onTap: widget.onTap,
      child: AspectRatio(
        aspectRatio: 4 / 5,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: widget.spot.mood.color, borderRadius: BorderRadius.circular(26)),
          child: Stack(fit: StackFit.expand, children: [
            PageView.builder(
              controller: _page,
              itemCount: list.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) {
                final m = list[i];
                return Stack(fit: StackFit.expand, children: [
                  if (m.mediaUrl != null && !m.isVideo)
                    NetImage(m.mediaUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                  else
                    Center(child: Icon(m.isVideo ? Icons.play_circle_fill_rounded : Icons.photo_outlined, size: 56, color: widget.spot.mood.onColor)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Color(0x66000000), Color(0x00000000), Color(0x00000000), Color(0xAA000000)],
                        stops: [0, 0.25, 0.6, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14, right: 14, bottom: 14,
                    child: Row(children: [
                      personAvatarOf(m.author, size: 30),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text('${m.author.name} · ${_ago(m.createdAt)}',
                              style: LoclType.textStrong.copyWith(color: Colors.white, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (m.caption != null && m.caption!.isNotEmpty)
                            Text(m.caption!, style: LoclType.text.copyWith(color: Colors.white, fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                    ]),
                  ),
                ]);
              },
            ),
            Positioned(
              left: 14, top: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: fresh ? LoclColors.pink : Colors.black54, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(fresh ? 'LIVE-FENSTER' : 'HEUTE HIER',
                      style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 0.8)),
                ]),
              ),
            ),
            if (list.length > 1)
              Positioned(
                right: 14, top: 18,
                child: Row(children: [
                  for (var i = 0; i < list.length && i < 8; i++)
                    Container(
                      width: i == _i ? 16 : 6, height: 6,
                      margin: const EdgeInsets.only(left: 4),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: i == _i ? 1 : 0.5), borderRadius: BorderRadius.circular(3)),
                    ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
