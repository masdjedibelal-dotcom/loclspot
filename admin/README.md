# dale Admin-Dashboard

Web-Dashboard nur für Admins (Tabelle `public.app_admins`). Eigenes Netlify-Projekt, Base directory `admin`.

## Aufbau
- `src/` – einseitige Web-App (reines JavaScript, gebündelt mit esbuild). Seiten: Übersicht (KPIs), Moderation, Nutzer, Aktivitäten, Gruppen, Listen, Events, Feedback, Protokoll.
- Alle Daten laufen über die Supabase Edge Function `admin` (`supabase/functions/admin`). Sie prüft bei jedem Aufruf das Login-Token und `app_admins` und arbeitet erst dann mit der Service-Rolle. Im Browser liegt nur der öffentliche Schlüssel (wie in der App).
- Jede Änderung landet in `public.admin_log`. Ausblenden schreibt in `public.admin_hidden` (wirkt über `is_hidden()` überall in der App).
- Spot-Namen kommen live über die App-Funktionen `place-details` und `places-search` (mit dem Admin-Login, gleiche Tageslimits).

## Anmelden
Per E-Mail-Code an die Adresse des dale-Kontos (keine neuen Konten). In Supabase unter Authentication → URL Configuration die Dashboard-Adresse bei "Redirect URLs" eintragen, damit auch der Link in der E-Mail funktioniert.

## Netlify
New project → Import from GitHub → `loclspot` → Base directory `admin` (Build-Befehl und Ordner stehen in `admin/netlify.toml`). Keine Umgebungsvariablen nötig.

## PostHog
Sobald in Supabase das Secret `POSTHOG_PERSONAL_API_KEY` (Personal API Key mit den Scopes query:read und person:write; derselbe Key dient auch delete-account zum Löschen der PostHog-Person) gesetzt ist, zeigt die Übersicht tägliche Nutzer, Screens, Ereignisse und Fehler. Optional `POSTHOG_PROJECT_ID` (Standard 329628) und `POSTHOG_HOST` (Standard https://eu.posthog.com).

## Lokal
`npm install && npm run dev` → http://localhost:8787
