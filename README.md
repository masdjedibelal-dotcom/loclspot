# loclspot

Flutter-App **locl**: Spots in deiner Stadt, Listen von Freunden und Creators, Communities mit echten Treffen.

## Keys einrichten

Keine API-Keys im Code. Sie kommen zur Build-Zeit dazu:

1. `dart_defines.example.json` nach `dart_defines.json` kopieren und Keys eintragen (die Datei ist in `.gitignore`).
2. `ios/Flutter/Secrets.xcconfig.example` nach `ios/Flutter/Secrets.xcconfig` kopieren und den Google-Maps-Key eintragen (für die Karte auf iOS).
3. Starten mit:

```bash
flutter run --dart-define-from-file=dart_defines.json
```

Supabase-URL und Anon-Key dürfen öffentlich sein (Zugriff regeln die Row-Level-Security-Policies). Sie lassen sich trotzdem per `SUPABASE_URL` und `SUPABASE_ANON_KEY` überschreiben.

## Designsystem

Das neue Designsystem liegt in `lib/design/` (Farben, Schriften, Buttons, Chips, Avatare mit Story-Ring, Spot-Karte, Listen-Kachel, schwebende Tab-Leiste). Import:

```dart
import 'package:mingalive/design/locl_design.dart';
```

Vorschau aller Bausteine ohne Login und Backend:

```bash
flutter run -t lib/main_gallery.dart
```

Tests: `flutter test`
