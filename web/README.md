# dale Website (Netlify)

Landingpage, Teilen-Seiten und Rechtstexte für dale.

| Pfad | Was |
|---|---|
| `/` | Landingpage, Hinweis „Startet in München“ und Warteliste für andere Städte (Abschnitt `#nicht-muenchen`) |
| `/api/warteliste` | Edge Function `waitlist`: Formular -> Supabase RPC `join_waitlist` (Migration `20261215120000_regions_waitlist.sql`) |
| `/a/{id}` | Teilen-Seite einer Aktivität mit Vorschau (Edge Function `share`, liest RPC `share_meetup`) |
| `/@{username}` | Profil-Link, Hinweis + App laden |
| `/app` | Weiterleitung in den App Store |
| `/datenschutz`, `/impressum`, `/nutzungsbedingungen`, `/community-regeln` | Rechtstexte (Entwürfe, gelb markiert) |
| `/.well-known/apple-app-site-association` | Universal Links für `C2J6T7FN33.com.masdjedi.locl` |

## Einrichten in Netlify
1. *Add new site → Import from Git →* Repo `loclspot`, Branch `main`.
2. **Base directory:** `web` (Rest kommt aus `netlify.toml`).
3. Optional unter *Environment variables:* `SUPPORT_EMAIL` (sonst `hallo@daleapp.de`).
   `SUPABASE_URL` / `SUPABASE_ANON_KEY` nur, falls sich das Supabase-Projekt ändert.
4. Domain kaufen/verbinden. Netlify setzt `URL` automatisch, danach einmal neu deployen.
5. Warteliste: braucht keine Netlify Forms mehr, sie landet in Supabase (Tabelle `waitlist`, Dashboard „Warteliste“).

## Lokal ansehen
```
cd web && node build.mjs && npx serve dist
```
(Die Teilen-Seiten brauchen `netlify dev`.)

## Nach dem Domainkauf
- In GitHub unter *Settings → Secrets and variables → Actions → Variables* `APP_LINK_DOMAIN=<domain>` anlegen (ohne https). Der nächste Build schaltet damit Universal Links ein und setzt `LEGAL_BASE_URL`.
- `supabase/share_meetup.sql` ist in Supabase eingespielt (13.12.).
