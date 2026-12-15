-- Spot-Namen aus OpenStreetMap statt live von Google (Belal 15.12., Kosten).
--
-- OSM-Daten (ODbL) dürfen wir speichern: Name, Art, Adresse, Öffnungszeiten,
-- Koordinaten. Google fragen wir nur noch auf der Spot-Seite (Bewertung,
-- Fotos). Neue Spots aus OSM haben anfangs keine google_place_id; die sucht
-- place-details beim ersten Öffnen kostenlos nach (Text Search, nur IDs).

alter table public.spots alter column google_place_id drop not null;

alter table public.spots
  add column if not exists osm_id text,
  add column if not exists name text,
  add column if not exists kind text,
  add column if not exists kind_label text,
  add column if not exists address text,
  add column if not exists district text,
  add column if not exists opening_hours text,
  add column if not exists website text,
  add column if not exists fame smallint not null default 0,
  add column if not exists chain boolean not null default false,
  add column if not exists osm_synced_at timestamptz;

create unique index if not exists spots_osm_id_key on public.spots (osm_id);

-- Zwischentabelle für den Import (nur Service-Rolle, keine Policies).
create table if not exists public.osm_import (
  osm_id text primary key,
  lat double precision not null,
  lng double precision not null,
  name text not null,
  category text not null,
  kind text,
  kind_label text,
  address text,
  district text,
  opening_hours text,
  website text,
  fame smallint not null default 0,
  chain boolean not null default false
);
alter table public.osm_import enable row level security;

-- Übernimmt osm_import in spots:
-- 1. bekannte OSM-Spots auffrischen,
-- 2. bestehende Google-Spots ohne OSM-Verknüpfung mit dem nächsten
--    OSM-Ort verbinden (gleiche Kategorie bis 40 m, sonst bis 15 m),
-- 3. alle übrigen OSM-Orte als neue Spots anlegen.
-- Koordinaten kommen danach aus OSM (dauerhaft erlaubt).
create or replace function public.osm_apply(p_city text default 'München')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  n_refresh int;
  n_linked int;
  n_new int;
  n_gone int := 0;
begin
  update spots s set
    name = o.name, kind = o.kind, kind_label = o.kind_label, address = o.address, district = o.district,
    opening_hours = o.opening_hours, website = o.website, fame = o.fame, chain = o.chain,
    lat = o.lat, lng = o.lng, location_cached_at = null, osm_synced_at = now()
  from osm_import o
  where s.osm_id = o.osm_id;
  get diagnostics n_refresh = row_count;

  with cand as (
    select s.id as spot_id, o.osm_id,
      sqrt(power((s.lat - o.lat) * 111320, 2) + power((s.lng - o.lng) * 111320 * cos(radians(s.lat)), 2)) as m,
      (s.category = o.category) as same
    from spots s
    join osm_import o
      on o.lat between s.lat - 0.0004 and s.lat + 0.0004
     and o.lng between s.lng - 0.0006 and s.lng + 0.0006
    where s.osm_id is null and s.lat is not null
      and not exists (select 1 from spots x where x.osm_id = o.osm_id)
  ),
  ok as (
    select * from cand where (same and m <= 40) or m <= 15
  ),
  best_spot as (
    select distinct on (spot_id) spot_id, osm_id, m, same from ok order by spot_id, same desc, m
  ),
  pick as (
    select distinct on (osm_id) spot_id, osm_id from best_spot order by osm_id, same desc, m
  )
  update spots s set osm_id = p.osm_id
  from pick p where s.id = p.spot_id;
  get diagnostics n_linked = row_count;

  update spots s set
    name = o.name, category = o.category, kind = o.kind, kind_label = o.kind_label, address = o.address,
    district = o.district, opening_hours = o.opening_hours, website = o.website, fame = o.fame, chain = o.chain,
    lat = o.lat, lng = o.lng, location_cached_at = null, osm_synced_at = now()
  from osm_import o
  where s.osm_id = o.osm_id and s.osm_synced_at is null;

  insert into spots (osm_id, name, category, kind, kind_label, address, district, opening_hours, website, fame, chain,
                     city, lat, lng, osm_synced_at)
  select o.osm_id, o.name, o.category, o.kind, o.kind_label, o.address, o.district, o.opening_hours, o.website,
         o.fame, o.chain, p_city, o.lat, o.lng, now()
  from osm_import o
  where not exists (select 1 from spots s where s.osm_id = o.osm_id);
  get diagnostics n_new = row_count;

  -- In OSM verschwunden (geschlossen): ausblenden. Nur bei vollständigem
  -- Import, damit ein kaputter Download nicht alles versteckt.
  if (select count(*) from osm_import) > 5000 then
    update spots s set hidden = true
    where s.osm_id is not null and not s.hidden
      and not exists (select 1 from osm_import o where o.osm_id = s.osm_id);
    get diagnostics n_gone = row_count;
  end if;

  return jsonb_build_object('refreshed', n_refresh, 'linked', n_linked, 'new', n_new, 'gone', n_gone);
end;
$$;

revoke all on function public.osm_apply(text) from public, anon, authenticated;

-- Laden: Die GitHub-Action "OSM München laden" (montags) schreibt die Orte
-- mit dem Service-Schlüssel per osm_load() in osm_import und ruft danach
-- osm_apply() auf. Nur die Service-Rolle darf beides.
create or replace function public.osm_load(p_rows jsonb, p_reset boolean default false)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  n int;
begin
  if p_reset then
    truncate osm_import;
  end if;
  insert into osm_import
  select * from jsonb_populate_recordset(null::osm_import, p_rows)
  on conflict (osm_id) do nothing;
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke all on function public.osm_load(jsonb, boolean) from public, anon, authenticated;
grant execute on function public.osm_load(jsonb, boolean) to service_role;
grant execute on function public.osm_apply(text) to service_role;
