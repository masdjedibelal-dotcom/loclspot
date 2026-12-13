-- Demo-Bots abschalten (VORBEREITET, NICHT AUSGEFÜHRT).
-- Erst auf Belals ausdrückliches Wort einspielen.
--
-- Schritt 1: Bots hören auf zu posten, zu planen und zu antworten.
select cron.unschedule(jobname) from cron.job
 where jobname in ('demo-tick', 'demo-dm', 'demo-life');
--
-- Schritt 2 (sanft, umkehrbar): Bot-Inhalte für alle ausblenden, ohne zu löschen.
-- Setzt is_hidden-Logik nicht voraus: Bots werden einfach nicht mehr geliefert.
create or replace function public.demo_visible(author uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select not coalesce((select p.is_demo from profiles p where p.id = author), false)
$$;
-- In den Lese-Policies von moments, meetups, group_messages und lists
-- "and public.demo_visible(<autor-spalte>)" ergänzen (eigene Migration, Karte vorher).
--
-- Schritt 3 (endgültig): Edge Function `demo` mit action "clear" aufrufen
-- (Header x-demo-secret) – löscht Bots samt Inhalten. Nicht umkehrbar.
