-- Start nur in München (Belal 15.12.).
-- 1) regions: Gebiete, in denen dale läuft. App und Edge Functions lesen sie;
--    eine neue Stadt = neue Zeile mit live = true (kein App-Build nötig).
-- 2) waitlist: Warteliste für alle anderen Städte, aus App und Website.
--    Lesen nur über das Admin-Dashboard (Service-Rolle).
-- Rückgängig: drop function public.join_waitlist(text,text,boolean,double precision,double precision,text);
--             drop view public.waitlist_cities; drop table public.waitlist; drop table public.regions;

create table if not exists public.regions (
  id text primary key,
  name text not null,
  lat double precision not null,
  lng double precision not null,
  radius_km double precision not null check (radius_km > 0 and radius_km <= 100),
  live boolean not null default false,
  sort int not null default 0,
  created_at timestamptz not null default now()
);

insert into public.regions (id, name, lat, lng, radius_km, live, sort)
values ('muenchen', 'München', 48.1374, 11.5755, 25, true, 0)
on conflict (id) do nothing;

alter table public.regions enable row level security;
drop policy if exists regions_read on public.regions;
create policy regions_read on public.regions for select to anon, authenticated using (true);
revoke insert, update, delete on public.regions from anon, authenticated;
grant select on public.regions to anon, authenticated;

create table if not exists public.waitlist (
  id uuid primary key default gen_random_uuid(),
  city text not null check (char_length(city) between 2 and 60),
  -- für Auswertung: Kleinbuchstaben, ohne Leerzeichen am Rand
  city_key text generated always as (lower(btrim(city))) stored,
  email text check (email is null or (char_length(email) <= 200 and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  user_id uuid references auth.users(id) on delete cascade,
  push boolean not null default false,
  -- nur grob (eine Nachkommastelle, ca. 10 km), zum Zählen nach Gegend
  lat numeric(4,1),
  lng numeric(4,1),
  source text not null default 'app' check (source in ('app', 'web')),
  notified_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists waitlist_city_idx on public.waitlist (city_key, created_at desc);
create unique index if not exists waitlist_user_city_uq on public.waitlist (user_id, city_key) where user_id is not null;
create unique index if not exists waitlist_email_city_uq on public.waitlist (lower(email), city_key) where email is not null;

alter table public.waitlist enable row level security;
-- Keine Policies: niemand liest oder schreibt direkt. Eintragen nur über
-- join_waitlist, lesen nur die Service-Rolle (Edge Function admin).
revoke all on public.waitlist from anon, authenticated;

-- Eintragen (App: angemeldet; Website: anonym). Doppelte Einträge werden
-- zusammengeführt. Schutz gegen Fluten: höchstens 400 anonyme Einträge pro Stunde.
create or replace function public.join_waitlist(
  p_city text,
  p_email text default null,
  p_push boolean default false,
  p_lat double precision default null,
  p_lng double precision default null,
  p_source text default 'app'
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  c text := btrim(coalesce(p_city, ''));
  e text := nullif(lower(btrim(coalesce(p_email, ''))), '');
begin
  if char_length(c) < 2 or char_length(c) > 60 then
    raise exception 'Stadt fehlt';
  end if;
  if e is null and uid is null then
    raise exception 'E-Mail fehlt';
  end if;
  if uid is null and (select count(*) from public.waitlist where user_id is null and created_at > now() - interval '1 hour') >= 400 then
    raise exception 'Gerade zu viele Einträge, bitte später nochmal';
  end if;

  if uid is not null then
    begin
      insert into public.waitlist (city, email, user_id, push, lat, lng, source)
      values (c, e, uid, coalesce(p_push, false), round(p_lat::numeric, 1), round(p_lng::numeric, 1), 'app')
      on conflict (user_id, city_key) where user_id is not null
      do update set email = coalesce(excluded.email, waitlist.email),
                    push = excluded.push or waitlist.push,
                    lat = coalesce(excluded.lat, waitlist.lat),
                    lng = coalesce(excluded.lng, waitlist.lng);
    exception when unique_violation then
      -- E-Mail steht für diese Stadt schon drin (z. B. über die Website).
      insert into public.waitlist (city, user_id, push, lat, lng, source)
      values (c, uid, coalesce(p_push, false), round(p_lat::numeric, 1), round(p_lng::numeric, 1), 'app')
      on conflict (user_id, city_key) where user_id is not null do update set push = excluded.push or waitlist.push;
    end;
  else
    insert into public.waitlist (city, email, push, source)
    values (c, e, false, 'web')
    on conflict (lower(email), city_key) where email is not null
    do nothing;
  end if;
end;
$$;

revoke all on function public.join_waitlist(text, text, boolean, double precision, double precision, text) from public;
grant execute on function public.join_waitlist(text, text, boolean, double precision, double precision, text) to anon, authenticated;

-- Übersicht nach Stadt fürs Dashboard (nur Service-Rolle).
create or replace view public.waitlist_cities
with (security_invoker = true) as
select
  min(city) as city,
  city_key,
  count(*)::int as total,
  count(*) filter (where push)::int as push,
  count(email)::int as email,
  count(*) filter (where created_at > now() - interval '7 days')::int as last7,
  max(created_at) as last_at
from public.waitlist
group by city_key;
revoke all on public.waitlist_cities from anon, authenticated;
