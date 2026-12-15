# Tracking in dale (PostHog)

Code: `lib/app/data/analytics.dart`. Projekt: PostHog EU-Cloud (Frankfurt), Organisation „dale“, eigenes Projekt-ID 400526 (nur App, nicht teo),
UI https://eu.posthog.com, Ingest https://eu.i.posthog.com.

## Grundsätze

- Kein natives SDK, keine Werbe-ID (IDFA), kein ATT-Dialog, kein Autocapture, keine Session-Replays.
- `distinct_id` = Supabase-Konto-ID (`auth.users.id`). Vor dem Login eine flüchtige Sitzungs-ID
  (nur im Speicher, ohne Personenprofil), beim Login per `$identify` verknüpft.
- Keine Inhalte: keine Texte, Fotos, Orte, Koordinaten, Namen. Eigenschaften nur feste Werte.
- `$geoip_disable: true` an jedem Event, und in PostHog ist „Discard client IP data“ an (IP wird nicht gespeichert).
- Schalter „Nutzungsstatistik teilen“ in Einstellungen › Privatsphäre (Standard an). Aus = nichts wird gesammelt.
- Gesendet wird nur in Release-Builds (TestFlight/App Store). Debug nur mit `--dart-define=POSTHOG_DEBUG=true`.
- Konto löschen: Edge Function `delete-account` löscht die Person samt Events in PostHog,
  wenn das Supabase-Secret `POSTHOG_PERSONAL_API_KEY` (Scope `person:write`) gesetzt ist.

Jedes Event hat `$os`, `$os_version`, `$app_version`, `$app_build` (CI-Build-Nummer).

## Events

| Event | Eigenschaften | Wann |
|---|---|---|
| `app_opened` | `resume` | App-Start und Zurückkehren |
| `app_backgrounded` | | App geht in den Hintergrund |
| `screen_viewed` | `screen` | Seite: `tab_home`, `tab_discover`, `tab_community`, `tab_profile`, `spot`, `list`, `event`, `group`, `person`, `post_moment`, `search`, `map`, `day_plan`, `city_list`, `lists`, `events`, `friends`, `settings`, `inbox`, `bell`, `chat`, `moments` |
| `signed_up` / `signed_in` | `method` (apple, google, email) | Login; `signed_up` = Konto < 10 Min alt |
| `signed_out`, `account_deleted` | | |
| `age_confirmed` | | Geburtsdatum gesetzt (18+) |
| `username_set` | | |
| `interests_set` | `count`, `interests` | |
| `onboarding_completed` | | Einstieg fertig, App startet |
| `home_shown` | `quiet` (Ruhig-Modus), `activities` | Wechsel des Home-Modus |
| `spot_opened` | `category` | |
| `spot_saved`, `spot_visited` (`recommended`), `spot_checked_in`, `spot_question_asked` | | |
| `moments_viewed` | `count` | Momente-Viewer geöffnet |
| `moment_posted` | `media` (photo, video), `at_event`, `caption` | |
| `moment_reacted` | | |
| `activity_started` | `kind`, `join_mode`, `has_spot`, `has_time`, `in_group`, `at_event`, `activity`, `spots_needed` | |
| `activity_joined` / `activity_interested` | `status` | Zusage / Interesse |
| `activity_left`, `activity_arrived` | | |
| `chat_message_sent` | `chat` (activity, group, dm), `reply`, `image` | |
| `day_plan_requested` | `spots` | „Plan mir den Tag“ an Claude |
| `day_plan_received` | `ok`, `stops` | |
| `list_created` (`public`), `list_followed`, `spot_added_to_list` | | |
| `group_joined`, `group_left`, `event_going`, `person_followed` | | |
| `share_opened` / `shared` | `what` (activity, event, group, profile, story, day_plan, invite), `target` | Teilen-Blatt / wirklich geteilt |
| `link_opened` | `type` | Geteilter Link öffnet die App |
| `invite_accepted` | | |
| `report_sent` (`type`), `user_blocked` | | |
| `limit_hit` | `limit` (z. B. `limit_meetups`) | Tageslimit erreicht |
| `analytics_enabled` / `analytics_disabled` | | Schalter in Privatsphäre |
| `$exception` | `$exception_list`, `$exception_level`, `where` | Abstürze (`flutter`, `platform`) und Fehler, die als „Das hat nicht geklappt“ angezeigt wurden (`shown_to_user`) |

## KPIs fürs Admin-Dashboard (Vorschlag)

- Aktive Nutzer (DAU/WAU/MAU): eindeutige `distinct_id` mit `app_opened`.
- Funnel: `signed_up` → `onboarding_completed` → `activity_joined` oder `activity_started` (7 Tage).
- Kern-Aktion pro Woche: `activity_started`, `activity_joined`, `moment_posted`, `chat_message_sent`.
- Retention: Woche 1/4 nach `signed_up` mit `app_opened`.
- Ruhig-Modus-Anteil: `home_shown` mit `quiet = true`.
- KI-Nutzung/Kosten: `day_plan_requested` pro Tag.
- Stabilität: `$exception` pro 100 `app_opened`, nach `$app_build`.

Abfrage serverseitig in der Supabase Edge Function `admin` (Admin-Dashboard, PR 45) über
`POST https://eu.posthog.com/api/projects/400526/query/` mit HogQL. Beide Funktionen (`admin`, `delete-account`)
nutzen dasselbe Supabase-Secret `POSTHOG_PERSONAL_API_KEY`; der Key braucht die Scopes `query:read` und `person:write`.
