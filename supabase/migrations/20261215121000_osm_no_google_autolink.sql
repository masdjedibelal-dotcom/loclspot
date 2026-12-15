-- 15.12. (Belal: Döner-Liste zeigte falsche Orte): osm_apply hat Google-Spots
-- nur über Nähe (40 m gleiche Kategorie / 15 m sonst) mit OSM verknüpft und dabei
-- Name, Kategorie und Koordinaten überschrieben. In dichten Straßen erwischt das
-- den Nachbarladen ("Khana Khazana" statt Döner an der Theresienstraße).
-- Neu: Spots mit Google-place_id werden nicht mehr automatisch verknüpft.
-- Bestehende falsche Verknüpfungen löst dale-content beim Einspielen der Listen
-- (Namensvergleich), alle übrigen nur nach Belals Entscheidung.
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
    where s.osm_id is null and s.lat is not null and s.google_place_id is null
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
