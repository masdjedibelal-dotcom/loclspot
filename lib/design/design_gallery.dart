import 'package:flutter/material.dart';
import 'locl_design.dart';

/// Zeigt alle Bausteine des Designsystems auf einer Seite.
/// Start: `flutter run -t lib/main_gallery.dart`
class DesignGallery extends StatefulWidget {
  const DesignGallery({super.key});

  @override
  State<DesignGallery> createState() => _DesignGalleryState();
}

class _DesignGalleryState extends State<DesignGallery> {
  int _tab = 0;
  bool _joined = false;
  final Set<String> _interests = {'Kaffee', 'Natur'};

  static const _interestColors = {
    'Kaffee': LoclColors.sun,
    'Bars': LoclColors.violet,
    'Natur': LoclColors.mint,
    'Sport': LoclColors.sky,
    'Brunch': LoclColors.hotPink,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 60, 20, 120),
            children: [
              Text('locl', style: LoclType.heading.copyWith(color: LoclColors.pink)),
              const SizedBox(height: 4),
              const Text('Designsystem', style: LoclType.title),
              const SizedBox(height: 24),
              const LoclSectionLabel('Farben'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in [
                  LoclColors.pink, LoclColors.hotPink, LoclColors.sun,
                  LoclColors.violet, LoclColors.mint, LoclColors.sky,
                  LoclColors.ink, LoclColors.cream,
                ])
                  Container(
                    width: 52, height: 52,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(LoclRadius.s),
                      border: Border.all(color: LoclColors.line),
                    ),
                  ),
              ]),
              const SizedBox(height: 24),
              const LoclSectionLabel('Schrift'),
              const SizedBox(height: 10),
              const Text('Rein in deine Stadt.', style: LoclType.hero),
              const SizedBox(height: 6),
              const Text('Café Frischhut', style: LoclType.title),
              const Text('Lena war 3× hier. Bester Flat White im Viertel.', style: LoclType.text),
              const SizedBox(height: 24),
              const LoclSectionLabel('Buttons'),
              const SizedBox(height: 10),
              LoclButton(
                label: _joined ? 'Du bist dabei' : 'Ich bin dabei',
                icon: Icons.check_rounded,
                expand: true,
                variant: _joined ? LoclButtonVariant.success : LoclButtonVariant.primary,
                onPressed: () => setState(() => _joined = !_joined),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: LoclButton(label: 'Treffen planen', variant: LoclButtonVariant.dark, expand: true, onPressed: () {})),
                const SizedBox(width: 10),
                Expanded(child: LoclButton(label: 'Teilen', variant: LoclButtonVariant.soft, expand: true, onPressed: () {})),
              ]),
              const SizedBox(height: 24),
              const LoclSectionLabel('Chips'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 10, children: [
                for (final e in _interestColors.entries)
                  LoclChip(
                    label: e.key,
                    color: e.value,
                    selected: _interests.contains(e.key),
                    tilt: true,
                    onTap: () => setState(() {
                      _interests.contains(e.key) ? _interests.remove(e.key) : _interests.add(e.key);
                    }),
                  ),
              ]),
              const SizedBox(height: 24),
              const LoclSectionLabel('Story-Leiste'),
              const SizedBox(height: 10),
              const Row(children: [
                LoclAvatar(initials: 'M', background: LoclColors.blush, size: 54, storyRing: true),
                SizedBox(width: 12),
                LoclAvatar(initials: 'L', background: LoclColors.butter, size: 54, storyRing: true),
                SizedBox(width: 12),
                LoclAvatar(initials: 'T', background: LoclColors.ice, size: 54, storyRing: true),
                SizedBox(width: 12),
                LoclAvatarStack(avatars: [
                  LoclAvatar(initials: 'L', background: LoclColors.blush),
                  LoclAvatar(initials: 'T', background: LoclColors.ice),
                  LoclAvatar(initials: 'J', background: LoclColors.mintLight),
                ]),
              ]),
              const SizedBox(height: 24),
              const LoclSectionLabel('Spot-Karten'),
              const SizedBox(height: 10),
              SizedBox(
                height: 200,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  children: const [
                    LoclSpotCard(
                      name: 'Café Frischhut', meta: 'Café · 350 m · offen',
                      mood: LoclMood.coffee, moodWord: 'Kaffee',
                      friend: LoclAvatar(initials: 'L', background: LoclColors.blush),
                      friendText: 'Lena war hier',
                    ),
                    SizedBox(width: 12),
                    LoclSpotCard(
                      name: 'Zephyr Bar', meta: 'Bar · 1,2 km',
                      mood: LoclMood.evening, moodWord: 'Drinks',
                      friend: LoclAvatar(initials: 'S', background: LoclColors.mintLight),
                      friendText: 'Sara empfiehlt',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const LoclSectionLabel('Listen'),
              const SizedBox(height: 10),
              const Row(children: [
                Expanded(child: LoclListCover(
                  title: 'Frühstück in Schwabing', subtitle: '12 Spots · Mia Kraus',
                  color: LoclColors.sun,
                  owner: LoclAvatar(initials: 'M', background: LoclColors.blush))),
                SizedBox(width: 12),
                Expanded(child: LoclListCover(
                  title: 'Rooftops im Sommer', subtitle: '7 Spots · Jo',
                  color: LoclColors.violet,
                  owner: LoclAvatar(initials: 'J', background: LoclColors.lavender))),
              ]),
            ],
          ),
          Positioned(
            left: 14, right: 14, bottom: 22,
            child: LoclTabBar(
              items: LoclTabBar.defaultItems,
              currentIndex: _tab,
              onTap: (i) => setState(() => _tab = i),
            ),
          ),
        ],
      ),
    );
  }
}
