-- Belal 15.12. abends: Orte, die gerade beliebter werden, leben auf der Karte auf.
-- Nur Zahlen, keine Namen, ohne dale-Team-Profile (profiles.is_demo):
-- recent = Check-ins der letzten 30 Min., earlier = Check-ins 30-120 Min. davor.
-- Die App wertet "beliebter" erst ab 2 echten neuen Leuten und doppeltem Tempo.
create or replace function public.spot_live_trend(p_spot_ids uuid[])
returns table (spot_id uuid, recent int, earlier int)
language sql stable security definer set search_path = public as $$
  select s.id,
    (select count(*)::int from public.spot_visits v join public.profiles p on p.id = v.user_id
      where v.spot_id = s.id and not coalesce(p.is_demo, false)
        and v.checked_in_at > now() - interval '30 minutes'),
    (select count(*)::int from public.spot_visits v join public.profiles p on p.id = v.user_id
      where v.spot_id = s.id and not coalesce(p.is_demo, false)
        and v.checked_in_at <= now() - interval '30 minutes'
        and v.checked_in_at > now() - interval '120 minutes')
  from unnest(p_spot_ids[1:100]) as s(id)
  where auth.uid() is not null;
$$;
revoke all on function public.spot_live_trend(uuid[]) from public, anon;
grant execute on function public.spot_live_trend(uuid[]) to authenticated, service_role;
