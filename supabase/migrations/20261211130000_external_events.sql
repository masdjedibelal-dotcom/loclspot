-- Externe Events (z. B. Ticketmaster) als eigenständige, allgemeine Events.
-- Nutzer-Events pro Spot bleiben unverändert (source = 'user').

alter table public.events
  add column source text not null default 'user'
    check (source in ('user', 'ticketmaster')),
  add column external_id text,
  add column ticket_url text,
  add column image_url text,
  add column venue_name text,
  add column city text,
  add column category text,          -- z. B. party, konzert, comedy, sport, kultur
  add column lat double precision,
  add column lng double precision,
  add column synced_at timestamptz;

-- Externe Events haben keinen Host und nicht immer einen passenden Spot.
alter table public.events alter column host_id drop not null;
alter table public.events alter column spot_id drop not null;

-- Titel externer Events können länger sein.
alter table public.events drop constraint if exists events_title_check;
alter table public.events add constraint events_title_check
  check (char_length(title) between 2 and 200);

-- Nutzer-Events brauchen weiterhin Spot und Host, externe brauchen eine ID.
alter table public.events add constraint events_source_fields check (
  (source = 'user' and host_id is not null and spot_id is not null and external_id is null)
  or (source <> 'user' and external_id is not null)
);

-- Volle Unique-Constraint (NULLs zählen als verschieden), damit Upserts per source+external_id gehen.
alter table public.events add constraint events_external_unique unique (source, external_id);
create index events_geo_idx on public.events(lat, lng) where lat is not null;

-- Nutzer dürfen nur eigene 'user'-Events anlegen; externe schreibt nur die Edge Function (service role).
drop policy if exists events_insert on public.events;
create policy events_insert on public.events for insert to authenticated with check (
  source = 'user' and host_id = auth.uid()
  and (group_id is null or public.is_group_member(group_id)));

-- Ordnet externe Events dem nächsten Spot im Umkreis von ca. 100 m zu.
create or replace function public.match_external_events()
returns int language sql security invoker set search_path = public as $$
  with m as (
    select e.id as event_id, (
      select s.id from public.spots s
      where s.lat between e.lat - 0.001 and e.lat + 0.001
        and s.lng between e.lng - 0.0015 and e.lng + 0.0015
      order by (s.lat - e.lat)^2 + ((s.lng - e.lng) * 0.66)^2
      limit 1) as spot_id
    from public.events e
    where e.source <> 'user' and e.spot_id is null and e.lat is not null
  ), u as (
    update public.events e set spot_id = m.spot_id
    from m where e.id = m.event_id and m.spot_id is not null
    returning 1
  )
  select count(*)::int from u;
$$;
revoke execute on function public.match_external_events() from public, anon, authenticated;
