-- Eigene Ortsfotos (Belal 15.12.): einmal laden, behalten, nicht bei jedem
-- App-Start neu bei Google fragen. Google-Fotos dürfen wir nicht speichern
-- (EEA-Terms), freie Fotos von Wikimedia Commons schon (mit Quellenangabe).
--
-- Weg: OSM-Ort -> wikidata (Q-Nummer) -> Wikidata-Bild (P18) -> Commons-Datei.
-- Die Edge Function "spot-photos" prüft Lizenz und Urheber, legt das Bild
-- (960 px) im Bucket spot-photos ab und trägt es hier ein. Hat ein Ort kein
-- eigenes Foto, fragt die App wie bisher Google (nur Titelbild, je Sitzung).

alter table public.spots
  add column if not exists wikidata text,
  add column if not exists photo_url text,
  add column if not exists photo_credit text,
  add column if not exists photo_license text,
  add column if not exists photo_page text,
  add column if not exists photo_source text check (photo_source in ('commons', 'dale')),
  add column if not exists photo_checked_at timestamptz;

comment on column public.spots.photo_url is 'Eigenes Titelbild (Bucket spot-photos). Leer: App fragt Google.';
comment on column public.spots.photo_credit is 'Urheber für die Quellenangabe, z. B. "Max Muster".';
comment on column public.spots.photo_license is 'Lizenz-Kurzname, z. B. "CC BY-SA 4.0".';
comment on column public.spots.photo_page is 'Seite der Datei auf Wikimedia Commons.';
comment on column public.spots.photo_checked_at is 'Wann spot-photos zuletzt nach einem Foto gesucht hat.';

-- Welche Orte spot-photos als Nächstes ansieht.
create index if not exists spots_photo_todo on public.spots (photo_checked_at nulls first)
  where wikidata is not null and photo_url is null;

alter table public.osm_import add column if not exists wikidata text;

-- Öffentlicher Bucket, geschrieben nur von der Service-Rolle (keine Policies).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('spot-photos', 'spot-photos', true, 2097152, array['image/jpeg', 'image/webp', 'image/png'])
on conflict (id) do nothing;

-- osm_apply übernimmt jetzt auch die Wikidata-Nummer. Ändert sie sich, wird
-- neu nach einem Foto gesucht (ein dale-Foto bleibt immer). Fehlt sie im
-- Import (alte Datei), bleibt die bekannte Nummer stehen.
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
    photo_url = null, photo_credit = null, photo_license = null, photo_page = null, photo_source = null,
    photo_checked_at = null
  from osm_import o
  where s.osm_id = o.osm_id and o.wikidata is not null and s.wikidata is distinct from o.wikidata
    and s.photo_source is distinct from 'dale';

  update spots s set
    name = o.name, kind = o.kind, kind_label = o.kind_label, address = o.address, district = o.district,
    opening_hours = o.opening_hours, website = o.website, fame = o.fame, chain = o.chain,
    wikidata = coalesce(o.wikidata, s.wikidata),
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
    wikidata = coalesce(o.wikidata, s.wikidata),
    lat = o.lat, lng = o.lng, location_cached_at = null, osm_synced_at = now()
  from osm_import o
  where s.osm_id = o.osm_id and s.osm_synced_at is null;

  insert into spots (osm_id, name, category, kind, kind_label, address, district, opening_hours, website, fame, chain,
                     wikidata, city, lat, lng, osm_synced_at)
  select o.osm_id, o.name, o.category, o.kind, o.kind_label, o.address, o.district, o.opening_hours, o.website,
         o.fame, o.chain, o.wikidata, p_city, o.lat, o.lng, now()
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

-- osm_sync_finish füllt osm_import über die Spaltennamen (die Datei aus dem
-- Repo darf die neue Spalte haben oder nicht).
create or replace function public.osm_sync_finish()
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  st osm_sync_state;
  code int;
  body text;
  r jsonb;
begin
  select * into st from osm_sync_state where id = 1;
  if st.request_id is null or st.finished_at is not null then
    return jsonb_build_object('status', 'nichts zu tun');
  end if;
  select status_code, content into code, body from net._http_response where id = st.request_id;
  if code is null then
    return jsonb_build_object('status', 'wartet');
  end if;
  if code <> 200 or body is null or left(body, 1) <> '[' then
    update osm_sync_state set finished_at = now(), result = jsonb_build_object('error', code) where id = 1;
    return jsonb_build_object('error', code);
  end if;
  truncate osm_import;
  insert into osm_import (osm_id, lat, lng, name, category, kind, kind_label, address, district, opening_hours,
                          website, fame, chain, wikidata)
  select x.osm_id, x.lat, x.lng, x.name, x.category, x.kind, x.kind_label, x.address, x.district, x.opening_hours,
         x.website, coalesce(x.fame, 0), coalesce(x.chain, false), x.wikidata
  from jsonb_populate_recordset(null::osm_import, body::jsonb) x
  on conflict (osm_id) do nothing;
  r := osm_apply();
  update osm_sync_state set finished_at = now(), result = r where id = 1;
  return r;
end;
$$;

revoke all on function public.osm_sync_finish() from public, anon, authenticated;

-- Wöchentlicher Nachlauf (montags nach dem OSM-Abgleich): holt Fotos für
-- neu verknüpfte Orte. Kostet nichts (nur Wikimedia). Die Funktion prüft den
-- Aufruf wie events-sync über x-push-secret (push_hook_ok).
create or replace function public.spot_photos_cron()
 returns void language plpgsql security definer set search_path to 'public', 'vault', 'net'
as $function$
declare sec text;
begin
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_hook_secret';
  perform net.http_post(
    url := 'https://udawplxnzxhichyrjtii.supabase.co/functions/v1/spot-photos',
    body := '{"limit": 60}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', sec),
    timeout_milliseconds := 120000
  );
end $function$;

revoke all on function public.spot_photos_cron() from public, anon, authenticated;

select cron.schedule('spot-photos', '30 4 * * 1', 'select public.spot_photos_cron()');

-- Von Hand abgelehnte Fotos (unpassendes Motiv, Hochformat) tragen
-- photo_checked_at = '2099-01-01' und photo_url = null: der Nachlauf lässt
-- sie dann in Ruhe.

-- Bildnachweise für die Website (Seite "Quellen & Bildnachweise"): je Foto
-- Ort, Urheber, Lizenz und Quelle. Öffentlich lesbar, enthält keine Nutzerdaten.
create or replace function public.spot_photo_credits()
 returns table (name text, credit text, license text, page text)
 language sql stable security definer set search_path to 'public'
as $function$
  select min(s.name), s.photo_credit, s.photo_license, s.photo_page
  from spots s
  where s.photo_url is not null and s.photo_source = 'commons' and s.hidden = false
  group by s.photo_url, s.photo_credit, s.photo_license, s.photo_page
  order by 1
  limit 3000;
$function$;

revoke all on function public.spot_photo_credits() from public;
grant execute on function public.spot_photo_credits() to anon, authenticated, service_role;
