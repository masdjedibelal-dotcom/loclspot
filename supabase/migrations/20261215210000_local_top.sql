-- Bestenliste je Viertel (Belal 15.12. abends): "In Lehel/Maxvorstadt nur 2-3
-- Orte, das ist Müll." Die Edge Function local-top fragt einmal im Monat für
-- jedes zentrale Viertel bei Google die am besten bewerteten Bars, Restaurants,
-- Cafés und Erlebnisse ab und speichert NUR unsere Auswahl (Ort + Rang), keine
-- Bewertungen (Google-Bedingungen). Die App zeigt diese Orte zuerst.

create table if not exists public.local_top (
  area text not null,
  spot_id uuid not null references public.spots(id) on delete cascade,
  category text not null,
  rank smallint not null,
  refreshed_at timestamptz not null default now(),
  primary key (area, spot_id)
);
alter table public.local_top enable row level security;
drop policy if exists local_top_read on public.local_top;
create policy local_top_read on public.local_top for select using (true);
grant select on public.local_top to anon, authenticated;

-- Ausgewogene Auswahl im Umkreis (Belal 15.12.): spots-nearby lieferte die 200
-- "bekanntesten" Orte, am Odeonsplatz 140 Kirchen/Theater, nur 10 Bars und
-- 18 Restaurants. Hier je Kategorie eine feste Obergrenze, Bestenliste und
-- Top Spots zuerst, dann bekannter, mit Foto, mit Google-ID.
create or replace function public.spots_balanced(p_lat double precision, p_lng double precision, p_m integer default 1500)
returns setof public.spots
language sql stable security invoker set search_path = public
as $$
  with box as (
    select least(greatest(p_m, 300), 4000) / 111000.0 as dl,
           least(greatest(p_m, 300), 4000) / (111000.0 * cos(radians(p_lat))) as dg
  ), c as (
    select s.id, s.category, row_number() over (
      partition by s.category
      order by (exists (select 1 from local_top l where l.spot_id = s.id)
                or exists (select 1 from top_spots t where t.spot_id = s.id)) desc,
               s.fame desc, (s.photo_url is not null) desc, (s.google_place_id is not null) desc, s.id
    ) as rn
    from spots s, box
    where not s.hidden and s.category <> 'other'
      and s.lat between p_lat - box.dl and p_lat + box.dl
      and s.lng between p_lng - box.dg and p_lng + box.dg
  )
  select s.* from spots s join c on c.id = s.id
  where c.rn <= case c.category when 'food' then 40 when 'bar' then 40 when 'cafe' then 30 when 'culture' then 20
                                when 'nightlife' then 15 when 'sport' then 15 when 'outdoor' then 15 else 0 end
$$;
grant execute on function public.spots_balanced(double precision, double precision, integer) to anon, authenticated;

-- Monatlicher Neu-Durchlauf. Läuft täglich an, die Funktion selbst macht nur
-- etwas, wenn der letzte Durchlauf über 28 Tage her ist und das Google-Budget
-- "ok" ist (sonst am nächsten Tag erneut).
create or replace function public.local_top_cron()
 returns void language plpgsql security definer set search_path to 'public', 'vault', 'net'
as $function$
declare sec text;
begin
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_hook_secret';
  perform net.http_post(
    url := 'https://udawplxnzxhichyrjtii.supabase.co/functions/v1/local-top',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', sec),
    timeout_milliseconds := 150000
  );
end $function$;
revoke all on function public.local_top_cron() from public, anon, authenticated;

select cron.unschedule('local-top') where exists (select 1 from cron.job where jobname = 'local-top');
select cron.schedule('local-top', '15 3 * * *', 'select public.local_top_cron()');
