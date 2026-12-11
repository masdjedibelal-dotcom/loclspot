import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/demo_data.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/common.dart';

/// Treffen: Ort, wer kommt, Gruppen-Chat und Zusage.
class MeetupScreen extends StatefulWidget {
  const MeetupScreen({super.key, required this.meetupId});
  final String meetupId;

  @override
  State<MeetupScreen> createState() => _MeetupScreenState();
}

class _MeetupScreenState extends State<MeetupScreen> {
  final _input = TextEditingController();
  final List<ChatMessage> _sent = [];

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = store.meetup(widget.meetupId);
    if (m == null) {
      return const Scaffold(body: Center(child: Text('Treffen nicht gefunden', style: LoclType.text)));
    }
    final group = store.group(m.groupId);
    final spot = store.spot(m.spotId);
    final joined = store.isJoined(m.id);
    final top = MediaQuery.paddingOf(context).top;
    final messages = [...m.messages, ..._sent];
    return Scaffold(
      body: Column(children: [
        Expanded(
          child: ListView(padding: EdgeInsets.zero, children: [
            Container(
              height: 200 + top,
              color: LoclColors.mint,
              child: Stack(clipBehavior: Clip.hardEdge, children: [
                Positioned(right: -40, top: -30, child: Container(width: 200, height: 200,
                    decoration: const BoxDecoration(color: LoclColors.sun, shape: BoxShape.circle))),
                Positioned(left: 16, top: top + 8, child: const BackButtonRound(glass: true)),
                Positioned(
                  right: 28, top: top + 26,
                  child: Transform.rotate(
                    angle: 0.1,
                    child: Container(
                      width: 84, height: 92,
                      decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(24),
                          boxShadow: const [BoxShadow(color: Color(0x261B1230), blurRadius: 24, offset: Offset(0, 10))]),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(m.dayLong.toUpperCase(), style: LoclType.label.copyWith(fontSize: 11)),
                        Text('${m.start.day}', style: LoclType.title.copyWith(fontSize: 40, height: 1)),
                      ]),
                    ),
                  ),
                ),
                Positioned(
                  left: 20, right: 130, bottom: 18,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (group != null) Text('Gruppe ${group.name}', style: LoclType.textStrong.copyWith(fontSize: 13)),
                    Text(m.title, style: LoclType.title),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (spot != null)
                  SoftCard(
                    color: LoclColors.cream,
                    padding: const EdgeInsets.all(10),
                    onTap: () => LoclRoutes.spot(context, spot.id),
                    child: Row(children: [
                      Container(width: 44, height: 44,
                          decoration: BoxDecoration(color: spot.mood.color, borderRadius: BorderRadius.circular(14)),
                          child: Icon(Icons.place_rounded, color: spot.mood.onColor)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${spot.name}, ${m.timeText}', style: LoclType.textStrong),
                          Text([spot.distanceText, m.note].where((e) => e.isNotEmpty).join(' · '), style: LoclType.meta),
                        ]),
                      ),
                    ]),
                  ),
                const SizedBox(height: 12),
                Row(children: [
                  LoclAvatarStack(avatars: [
                    if (joined) personAvatar(DemoData.me),
                    for (final a in m.attendees.take(4)) personAvatar(a),
                  ], size: 34),
                  const SizedBox(width: 10),
                  Text('${store.attendeeCount(m)} sind dabei', style: LoclType.textStrong.copyWith(fontSize: 14)),
                ]),
                const SizedBox(height: 16),
                const LoclSectionLabel('Gruppen-Chat'),
                const SizedBox(height: 10),
                for (final msg in messages) _bubble(msg),
              ]),
            ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
            child: Column(children: [
              if (joined)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Nachricht an die Gruppe',
                          filled: true, fillColor: LoclColors.lilac,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    RoundIconButton(icon: Icons.send_rounded, label: 'Senden',
                        background: LoclColors.pink, foreground: LoclColors.white, onPressed: _send),
                  ]),
                ),
              LoclButton(
                label: joined ? 'Du bist dabei' : 'Ich bin dabei',
                icon: Icons.check_rounded,
                expand: true, height: 56,
                variant: joined ? LoclButtonVariant.success : LoclButtonVariant.primary,
                onPressed: () => store.toggleJoin(m.id),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  void _send() {
    final t = _input.text.trim();
    if (t.isEmpty) return;
    setState(() {
      _sent.add(ChatMessage(author: DemoData.me, text: t, mine: true));
      _input.clear();
    });
  }

  Widget _bubble(ChatMessage msg) {
    if (msg.mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8, left: 60),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: const BoxDecoration(
            color: LoclColors.pink,
            borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6)),
          ),
          child: Text(msg.text, style: LoclType.text.copyWith(fontSize: 14, color: LoclColors.white, fontWeight: FontWeight.w600)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 50),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        personAvatar(msg.author, size: 28),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: LoclColors.lilac,
              borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(6), bottomRight: Radius.circular(20)),
            ),
            child: Text.rich(TextSpan(style: LoclType.text.copyWith(fontSize: 14), children: [
              TextSpan(text: '${msg.author.firstName}\n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              TextSpan(text: msg.text),
            ])),
          ),
        ),
      ]),
    );
  }
}
