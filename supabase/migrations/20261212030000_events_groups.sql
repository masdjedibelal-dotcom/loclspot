-- 12.12.: "Wer kommt mit?" geht in Events auf. Jeder kann ein Event an einem Spot starten,
-- offen (alle) oder privat (nur Freunde = gegenseitig folgen). Dazu Gruppen-Empfehlungen.

drop policy if exists events_read on public.events;
create policy events_read on public.events for select using (
  is_public
  or host_id = auth.uid()
  or (group_id is not null and public.is_group_member(group_id))
  or (not is_public and group_id is null and public.is_friend(host_id))
);

drop policy if exists events_insert on public.events;
create policy events_insert on public.events for insert to authenticated with check (
  host_id = auth.uid() and public.is_adult() and (group_id is null or public.is_group_member(group_id))
);

-- Empfohlene Gruppen: Freunde in der Gruppe, Aktivität (Nachrichten der letzten 24 h),
-- Nähe (kommende Gruppen-Events im Umkreis von ca. 10 km) und Größe.
create or replace function public.recommended_groups(p_lat double precision, p_lng double precision)
returns table (group_id uuid, friends int, active int, near int, score double precision)
language sql stable security definer set search_path = public as $$
  with g as (
    select gr.id from public.groups gr
    where gr.is_public
      and not exists (select 1 from public.group_members m where m.group_id = gr.id and m.user_id = auth.uid())
  ),
  f as (
    select m.group_id, count(*)::int n from public.group_members m
    join g on g.id = m.group_id
    where public.is_friend(m.user_id)
    group by 1
  ),
  a as (
    select gm.group_id, count(*)::int n from public.group_messages gm
    join g on g.id = gm.group_id
    where gm.created_at > now() - interval '24 hours'
    group by 1
  ),
  e as (
    select ev.group_id, count(*)::int n from public.events ev
    join g on g.id = ev.group_id
    join public.spots s on s.id = ev.spot_id
    where ev.starts_at > now() - interval '3 hours'
      and p_lat is not null and s.lat is not null
      and abs(s.lat - p_lat) < 0.09 and abs(s.lng - p_lng) < 0.13
    group by 1
  ),
  c as (
    select m.group_id, count(*)::int n from public.group_members m join g on g.id = m.group_id group by 1
  )
  select g.id,
         coalesce(f.n, 0), coalesce(a.n, 0), coalesce(e.n, 0),
         coalesce(f.n, 0) * 5.0 + least(coalesce(a.n, 0), 20) * 0.5 + coalesce(e.n, 0) * 3.0 + ln(1 + coalesce(c.n, 0))
  from g
  left join f on f.group_id = g.id
  left join a on a.group_id = g.id
  left join e on e.group_id = g.id
  left join c on c.group_id = g.id
  order by 5 desc
  limit 30;
$$;
revoke execute on function public.recommended_groups(double precision, double precision) from public, anon;
grant execute on function public.recommended_groups(double precision, double precision) to authenticated;
