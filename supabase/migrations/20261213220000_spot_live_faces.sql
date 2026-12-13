-- Gesichter von eingecheckten Leuten auf Ort-Karten (Belal 13.12., Karte "Ja, Gesichter zeigen").
-- Nur Profilbild-IDs, max. 5 pro Ort, letzte 2 Stunden, nur mit Profilbild,
-- ohne einen selbst und ohne Blockierte (beide Richtungen). Kein Zeitpunkt.
create or replace function public.spot_live_faces(p_spot_ids uuid[])
returns table(spot_id uuid, user_id uuid)
language sql stable security definer set search_path = public as $$
  select x.spot_id, x.user_id from (
    select v.spot_id, v.user_id,
           row_number() over (partition by v.spot_id order by v.checked_in_at desc) n
    from public.spot_visits v
    join public.profiles p on p.id = v.user_id
    where auth.uid() is not null
      and v.spot_id = any(p_spot_ids[1:100])
      and v.checked_in_at > now() - interval '2 hours'
      and p.avatar_url is not null
      and v.user_id <> auth.uid()
      and not exists (select 1 from public.blocks b
        where (b.blocker_id = auth.uid() and b.blocked_id = v.user_id)
           or (b.blocker_id = v.user_id and b.blocked_id = auth.uid()))
  ) x where x.n <= 5;
$$;
revoke all on function public.spot_live_faces(uuid[]) from public, anon;
grant execute on function public.spot_live_faces(uuid[]) to authenticated;
