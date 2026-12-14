-- Profil-Zahlen (Belal 14.12.): Freunde (gegenseitig), Momente (alle je
-- gepostet), Aktivitäten (dabei gewesen, eigene mitgezählt, nur begonnene).
-- Besuchte Spots/Check-ins zählen nur still ins Level-Abzeichen.
-- Momente laufen nach 24 h ab, deshalb ein eigener Zähler.
create table if not exists public.profile_counters (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  moments_total int not null default 0
);
alter table public.profile_counters enable row level security;
-- Keine Policies: nur über die Funktionen unten erreichbar.

insert into public.profile_counters (user_id, moments_total)
  select author_id, count(*) from public.moments group by author_id
  on conflict (user_id) do update set moments_total = greatest(public.profile_counters.moments_total, excluded.moments_total);

create or replace function public.bump_moments_total() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profile_counters (user_id, moments_total) values (new.author_id, 1)
    on conflict (user_id) do update set moments_total = public.profile_counters.moments_total + 1;
  return new;
end $$;

drop trigger if exists moments_total_bump on public.moments;
create trigger moments_total_bump after insert on public.moments
  for each row execute function public.bump_moments_total();

create or replace function public.profile_stats(p_ids uuid[])
returns table (user_id uuid, moments int, activities int, visits int, friends int)
language sql stable security definer set search_path = public as $$
  select p.id,
    coalesce((select c.moments_total from public.profile_counters c where c.user_id = p.id), 0),
    ((select count(*) from public.meetup_joins j join public.meetups m on m.id = j.meetup_id
           where j.user_id = p.id and m.starts_at < now())
      + (select count(*) from public.meetups m where m.host_id = p.id and m.starts_at < now()))::int,
    (select count(*) from public.spot_visits v where v.user_id = p.id)::int,
    (select count(*) from public.follows a join public.follows b
       on b.follower_id = a.followee_id and b.followee_id = a.follower_id
       where a.follower_id = p.id)::int
  from public.profiles p
  where p.id = any(p_ids[1:100]);
$$;

revoke all on function public.profile_stats(uuid[]) from public, anon;
grant execute on function public.profile_stats(uuid[]) to authenticated;
