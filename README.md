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

## App-Aufbau (Redesign Dez. 2026)

`lib/main.dart` startet `LoclApp` aus `lib/app/`:

- `app/data/` – `LoclStore` (zentrale Daten), Modelle, `TripPlanner` (KI-Tagesplan mit Gemini, sonst Regelplan), `DemoData`
- `app/screens/` – Login, Interessen, Für dich, Karte, Spot, KI-Tripplan, Listen, Liste, Creator-Profil, Community, Treffen, Profil
- Spots und Creator-Listen kommen aus Supabase. Freunde, Gruppen und Treffen nutzen Beispieldaten, bis `supabase/migrations/20261211000000_social.sql` eingespielt ist.
- Die alten Screens in `lib/screens/` werden nicht mehr gestartet und können später weg.

## Build und TestFlight

Zwei GitHub-Workflows:

- **CI** (`.github/workflows/ci.yml`): `flutter analyze` und `flutter test` bei jedem Pull Request
- **iOS → TestFlight** (`.github/workflows/ios-testflight.yml`): bei jedem Push auf `main` oder per „Run workflow“. Baut, signiert über den App Store Connect API Key (kein Zertifikat im Repo) und lädt nach TestFlight hoch.

Benötigte Repo-Secrets (Settings › Secrets and variables › Actions):

| Secret | Woher |
|---|---|
| `ASC_KEY_ID`, `ASC_ISSUER_ID` | App Store Connect › Benutzer und Zugriff › Integrationen › Schlüssel (Rolle Admin) |
| `ASC_KEY_P8` | Inhalt der heruntergeladenen `.p8`-Datei |
| `APPLE_TEAM_ID` | developer.apple.com › Mitgliedschaft |
| `GOOGLE_MAPS_API_KEY` | Google Cloud Console, auf iOS-Bundle `com.masdjedi.locl` beschränkt |
| `GEMINI_API_KEY` (optional) | Google AI Studio, für den KI-Tripplan |
| `GOOGLE_IOS_CLIENT_ID`, `GOOGLE_REVERSED_CLIENT_ID` (optional) | nur für „Mit Google anmelden“ |

Bundle-ID: `com.masdjedi.locl`. Die App muss in App Store Connect angelegt sein, bevor der erste Upload klappt.
