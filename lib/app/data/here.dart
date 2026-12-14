import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_design.dart';
import 'live_now.dart';
import 'locl_store.dart';
import 'models.dart';

/// "Bist du gerade hier?" als Mitteilung (iOS-Geofencing über "dale/here").
/// Nur Orte deiner Aktivitäten (eigene oder zugesagte, heute/bald) und Orte,
/// an denen gerade Freunde sind (max. 18). Belal 13.12.: Standard aus, nur
/// per Schalter in den Einstellungen. Alles lokal auf dem Gerät (iOS-Regions-
/// überwachung + lokale Mitteilung), nichts geht an den Server.
/// Ohne Standortfreigabe "Immer" bleibt es beim Blatt in der App.
class HereService {
  HereService._();
  static const _ch = MethodChannel('dale/here');
  static const _askedKey = 'here.asked';
  static const _offKey = 'here.off';

  static bool get _ios => !kIsWeb && Platform.isIOS;

  /// "always", "whenInUse", "denied" oder "notDetermined".
  static Future<String> status() async {
    if (!_ios) return 'denied';
    try {
      return await _ch.invokeMethod<String>('status') ?? 'notDetermined';
    } catch (_) {
      return 'denied';
    }
  }

  static Future<bool> enabled() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_offKey) ?? true) && await status() == 'always';
  }

  static Future<void> setOff(bool off, LoclStore store) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offKey, off);
    await sync(store);
  }

  /// Regionen neu setzen (bei jedem Laden der Umgebung).
  static Future<void> sync(LoclStore store) async {
    if (!_ios || !store.signedIn) return;
    try {
      if (!await enabled()) {
        await _ch.invokeMethod('stop');
        return;
      }
      final friendSpots = LiveNow.of(store).friends.keys.toList();
      final now = store.now;
      // Eigene oder zugesagte Aktivitäten mit Ort, die heute laufen oder bald starten.
      final actIds = <String>{
        for (final m in [...store.meetups, ...store.allMeetups])
          if (m.spotId != null &&
              store.joinedMeetup(m) &&
              (m.startsAt == null || (m.startsAt!.isAfter(now.subtract(const Duration(hours: 3))) && m.startsAt!.isBefore(now.add(const Duration(hours: 24))))))
            m.spotId!,
      }.toList();
      final savedIds = actIds;
      final missing = [...friendSpots, ...savedIds].where((id) => store.spot(id)?.lat == null).toSet().toList();
      if (missing.isNotEmpty) await store.fetchSpots(missing);
      double dist(LoclSpot s) => s.lat == null ? 1e9 : distanceKm(store.lat, store.lng, s.lat!, s.lng!);
      final friends = friendSpots.map(store.spot).whereType<LoclSpot>().where((s) => s.lat != null).toList()
        ..sort((a, b) => dist(a).compareTo(dist(b)));
      final saved = savedIds.map(store.spot).whereType<LoclSpot>()
          .where((s) => s.lat != null && dist(s) < 30 && !friends.contains(s)).toList()
        ..sort((a, b) => dist(a).compareTo(dist(b)));
      // Aktivitäten zuerst (dort bist du verabredet), dann Freunde.
      final pick = {...saved, ...friends}.take(18);
      await _ch.invokeMethod('setRegions', [
        for (final s in pick) {'id': s.id, 'name': s.hasName ? s.name : '', 'lat': s.lat, 'lng': s.lng},
      ]);
    } catch (e) {
      debugPrint('Here: $e');
    }
  }

  /// Nach dem ersten Einchecken einmal erklären und um "Immer" bitten.
  static Future<void> offerAfterCheckIn(BuildContext context, LoclStore store) async {
    if (!_ios) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_askedKey) ?? false) return;
    if (await status() != 'whenInUse') return;
    await prefs.setBool(_askedKey, true);
    if (context.mounted) await explain(context, store);
  }

  /// Erklär-Blatt; danach fragt iOS selbst nach "Immer erlauben".
  static Future<void> explain(BuildContext context, LoclStore store) async {
    final st = await status();
    if (!context.mounted) return;
    final yes = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.where_to_vote_rounded, color: LoclColors.pink, size: 34),
            const SizedBox(height: 10),
            Text('Soll dale dich fragen, wenn du da bist?', style: LoclType.heading.copyWith(fontSize: 22)),
            const SizedBox(height: 8),
            // K19: ein Satz, der Rest aufklappbar.
            Text('Kommst du bei deiner Aktivität oder bei Freunden an, fragt dale kurz nach. Ein Tipp, und sie sehen dich.',
                style: LoclType.text.copyWith(fontSize: 15)),
            Theme(
              data: Theme.of(c).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 4),
                title: Text('Mehr erfahren', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.grey)),
                children: [
                  Text(
                    'Dafür braucht dale den Standort „Immer“. iOS prüft nur diese wenigen Orte direkt auf deinem iPhone. '
                    'dale verfolgt deinen Weg nicht, und dein Standort geht dafür nicht an unseren Server. Höchstens 3 Hinweise am Tag.',
                    style: LoclType.meta.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LoclButton(label: st == 'denied' ? 'In den Einstellungen erlauben' : 'Ja, fragen', expand: true, onPressed: () => Navigator.pop(c, true)),
            const SizedBox(height: 6),
            Center(child: TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Lieber nicht', style: LoclType.textStrong.copyWith(color: LoclColors.grey)))),
          ]),
        ),
      ),
    );
    if (yes != true) return;
    if (st == 'denied') {
      await openAppSettings();
      return;
    }
    try {
      await _ch.invokeMethod<String>('requestAlways');
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offKey, false);
    await sync(store);
  }
}
