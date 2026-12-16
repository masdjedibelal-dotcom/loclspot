-- People (Belal 16.12. abends): Leute zum Offline-Erleben finden.
-- - High Five = bestehende Tabelle follows. Gegenseitig = "Verbunden" (is_friend).
-- - Profil zeigt "Zusammen was erleben?": gemeinsame Bekannte, Interessen, Lieblingsspots,
--   Gruppen, Events und Aktivitäten. Kein Tageslimit für High Fives.
-- - Leute entdecken: 3 Vorschläge pro Tag, gemischt beim Geschlecht, wenig
--   Erwiderung senkt die Sichtbarkeit (kein Dating-Überschuss).
-- - Lieblingsspots aus dem Onboarding (fav_spots), privat; geteilt nur bei share_spots.

-- 1) Privatsphäre-Schalter
alter table public.user_settings
  add column if not exists show_people boolean not null default true,  -- andere sehen deine People / gemeinsame Bekannte
  add column if not exists suggest_me boolean not null default true,   -- erscheine in "Leute entdecken"
  add column if not exists share_spots boolean not null default false, -- Lieblingsspots für Gemeinsamkeiten nutzen
  add column if not exists show_age boolean not null default true;     -- Alter neben dem Namen

-- Einstellung eines anderen Nutzers lesen (ohne die Zeile freizugeben).
create or replace function public.people_pref(p_user uuid, p_key text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select case p_key
      when 'show_people' then s.show_people
      when 'suggest_me' then s.suggest_me
      when 'share_spots' then s.share_spots
      when 'show_age' then s.show_age end
    from user_settings s where s.user_id = p_user),
    case p_key when 'share_spots' then false else true end);
$$;
revoke execute on function public.people_pref(uuid, text) from public, anon, authenticated;

-- 2) Lieblingsspots (Onboarding: "War ich schon / Will ich hin"), nur selbst lesbar
create table if not exists public.fav_spots (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  spot_id uuid not null references public.spots(id) on delete cascade,
  kind text not null default 'been' check (kind in ('been', 'want')),
  created_at timestamptz not null default now(),
  primary key (user_id, spot_id)
);
alter table public.fav_spots enable row level security;
drop policy if exists fav_spots_own on public.fav_spots;
create policy fav_spots_own on public.fav_spots for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.fav_spots_limit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from fav_spots where user_id = new.user_id) >= 80 then
    raise exception 'limit_fav_spots';
  end if;
  return new;
end $$;
revoke execute on function public.fav_spots_limit() from public, anon, authenticated;
drop trigger if exists fav_spots_limit on public.fav_spots;
create trigger fav_spots_limit before insert on public.fav_spots for each row execute function public.fav_spots_limit();

-- Alle Lieblingsspots einer Person: angetippt oder dort gewesen.
create or replace function public.people_spots(p_user uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select spot_id from fav_spots where user_id = p_user
  union
  select spot_id from spot_visits where user_id = p_user;
$$;
revoke execute on function public.people_spots(uuid) from public, anon, authenticated;

-- Gegenseitige High Fives zweier beliebiger Personen.
create or replace function public.people_mutual(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from follows x join follows y on y.follower_id = x.followee_id and y.followee_id = x.follower_id
                 where x.follower_id = a and x.followee_id = b);
$$;
revoke execute on function public.people_mutual(uuid, uuid) from public, anon, authenticated;

-- 3) Was zwei Leute gemeinsam haben (Profil-Karte und Vorschläge).
create or replace function public.people_common_for(p_me uuid, p_other uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_people jsonb := '[]'::jsonb;
  v_people_n int := 0;
  v_interests text[] := '{}';
  v_spots jsonb := '[]'::jsonb;
  v_age int;
  v_groups jsonb := '[]'::jsonb;
  v_events jsonb := '[]'::jsonb;
  v_meetups int := 0;
begin
  -- Gemeinsame Bekannte: mit beiden verbunden, keiner blockiert, keiner verbirgt seine People.
  if public.people_pref(p_other, 'show_people') then
    select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'display_name', p.display_name, 'avatar_url', p.avatar_url)
             order by p.display_name) filter (where rn <= 3), '[]'::jsonb), count(*)
      into v_people, v_people_n
      from (
        select p.*, row_number() over (order by p.display_name) rn
          from profiles p
         where p.id not in (p_me, p_other)
           and public.people_mutual(p_me, p.id) and public.people_mutual(p_other, p.id)
           and public.people_pref(p.id, 'show_people')
           and not exists (select 1 from blocks b where (b.blocker_id = p_me and b.blocked_id = p.id) or (b.blocker_id = p.id and b.blocked_id = p_me))
      ) p;
  end if;

  select coalesce(array_agg(i order by i), '{}') into v_interests
    from (select unnest(interests) i from profiles where id = p_me
          intersect select unnest(interests) from profiles where id = p_other) t;

  -- Lieblingsspots nur, wenn beide es erlaubt haben. Nur Orte, nie Zeiten.
  if public.people_pref(p_me, 'share_spots') and public.people_pref(p_other, 'share_spots') then
    select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'category', s.category, 'district', s.district) order by s.name), '[]'::jsonb)
      into v_spots
      from (select s.* from spots s
             where s.id in (select public.people_spots(p_me)) and s.id in (select public.people_spots(p_other))
               and not s.hidden and s.name is not null
             order by s.name limit 5) s;
  end if;

  -- Gemeinsame Gruppen (alle Gruppen sind öffentlich), bis 3.
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name) order by g.name), '[]'::jsonb) into v_groups
    from (select g.* from groups g
           where g.is_public
             and exists (select 1 from group_members m where m.group_id = g.id and m.user_id = p_me)
             and exists (select 1 from group_members m where m.group_id = g.id and m.user_id = p_other)
           order by g.name limit 3) g;

  -- Gemeinsame öffentliche Events (dabei oder interessiert), letzte 60 Tage und kommende, bis 3.
  select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'title', e.title, 'starts_at', e.starts_at) order by e.starts_at desc), '[]'::jsonb) into v_events
    from (select e.* from events e
           where e.is_public and e.starts_at > now() - interval '60 days'
             and exists (select 1 from event_attendees a where a.event_id = e.id and a.user_id = p_me)
             and exists (select 1 from event_attendees a where a.event_id = e.id and a.user_id = p_other)
           order by e.starts_at desc limit 3) e;

  -- Aktivitäten, bei denen beide dabei waren (Gastgeber oder mitgemacht).
  select count(*) into v_meetups
    from meetups mt
   where (mt.host_id = p_me or exists (select 1 from meetup_joins j where j.meetup_id = mt.id and j.user_id = p_me))
     and (mt.host_id = p_other or exists (select 1 from meetup_joins j where j.meetup_id = mt.id and j.user_id = p_other));

  if public.people_pref(p_other, 'show_age') then
    select extract(year from age(current_date, birthdate))::int into v_age from user_private where user_id = p_other;
  end if;

  return jsonb_build_object(
    'people', v_people, 'people_count', v_people_n,
    'interests', to_jsonb(v_interests),
    'spots', v_spots,
    'groups', v_groups,
    'events', v_events,
    'activities', v_meetups,
    'age', v_age,
    'i_gave', exists (select 1 from follows where follower_id = p_me and followee_id = p_other),
    'they_gave', exists (select 1 from follows where follower_id = p_other and followee_id = p_me)
  );
end $$;
revoke execute on function public.people_common_for(uuid, uuid) from public, anon, authenticated;

create or replace function public.people_common(p_other uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null or p_other is null or p_other = auth.uid() or public.is_blocked(p_other) then
    return null;
  end if;
  return public.people_common_for(auth.uid(), p_other);
end $$;
revoke execute on function public.people_common(uuid) from public, anon;
grant execute on function public.people_common(uuid) to authenticated;

-- 4) Vorschläge: 3 pro Tag, für den Tag gemerkt.
create table if not exists public.people_daily (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  ids uuid[] not null default '{}',
  primary key (user_id, day)
);
alter table public.people_daily enable row level security;
drop policy if exists people_daily_own on public.people_daily;
create policy people_daily_own on public.people_daily for select to authenticated using (user_id = auth.uid());

create or replace function public.people_suggestions() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_me uuid := auth.uid();
  -- Neue Vorschläge jeden Morgen um 9 Uhr (Berliner Zeit).
  v_day date := ((now() at time zone 'Europe/Berlin') - interval '9 hours')::date;
  v_ids uuid[];
  v_my_gender text;
  v_other int := 0;
  r record;
begin
  if v_me is null then return '[]'::jsonb; end if;
  select ids into v_ids from people_daily where user_id = v_me and day = v_day;

  if v_ids is null then
    v_ids := '{}';
    select gender into v_my_gender from user_private where user_id = v_me;
    for r in
      with me as (select interests, (select birthdate from user_private where user_id = v_me) bd from profiles where id = v_me),
      cand as (
        select p.id, up.gender, up.birthdate,
          (select count(*) from follows a join follows b on b.follower_id = a.followee_id and b.followee_id = a.follower_id
            where a.follower_id = v_me and public.people_mutual(p.id, a.followee_id)) as mutual_n,
          coalesce(array_length(array(select unnest(p.interests) intersect select unnest(me.interests)), 1), 0) as int_n,
          case when public.people_pref(v_me, 'share_spots') and public.people_pref(p.id, 'share_spots')
               then (select count(*) from (select public.people_spots(v_me) intersect select public.people_spots(p.id)) z) else 0 end as spot_n,
          (select count(*) from group_members a join group_members b on b.group_id = a.group_id
            where a.user_id = v_me and b.user_id = p.id) as group_n,
          (select count(*) from event_attendees a join event_attendees b on b.event_id = a.event_id
            join events e on e.id = a.event_id and e.is_public and e.starts_at > now() - interval '60 days'
            where a.user_id = v_me and b.user_id = p.id) as event_n,
          case when me.bd is not null and up.birthdate is not null and abs(extract(year from age(me.bd, up.birthdate))) <= 6 then 1 else 0 end as age_ok,
          -- High Fives der letzten 30 Tage, die niemand erwidert hat: senkt die Sichtbarkeit.
          (select count(*) from follows f where f.follower_id = p.id and f.created_at > now() - interval '30 days'
             and not exists (select 1 from follows g where g.follower_id = f.followee_id and g.followee_id = p.id)) as unanswered
        from profiles p
        cross join me
        join user_private up on up.user_id = p.id and up.birthdate <= (current_date - interval '18 years')::date
        where p.id <> v_me and not p.is_demo and p.username is not null
          and public.people_pref(p.id, 'suggest_me')
          and not exists (select 1 from follows f where f.follower_id = v_me and f.followee_id = p.id)
          and not exists (select 1 from blocks b where (b.blocker_id = v_me and b.blocked_id = p.id) or (b.blocker_id = p.id and b.blocked_id = v_me))
          and not exists (select 1 from people_daily d where d.user_id = v_me and d.day > v_day - 14 and p.id = any(d.ids))
      )
      select id, gender, mutual_n * 3 + spot_n * 2 + event_n * 2 + group_n + int_n + age_ok - least(unanswered, 10) * 0.6 + random() * 0.8 as score
        from cand
       where mutual_n + spot_n + int_n + group_n + event_n > 0
       order by score desc
       limit 40
    loop
      exit when array_length(v_ids, 1) >= 3;
      -- Gemischt: höchstens eine Person des anderen Geschlechts pro Tag.
      if v_my_gender is not null and r.gender is not null and r.gender <> v_my_gender then
        continue when v_other >= 1;
        v_other := v_other + 1;
      end if;
      v_ids := v_ids || r.id;
    end loop;
    insert into people_daily (user_id, day, ids) values (v_me, v_day, v_ids)
      on conflict (user_id, day) do update set ids = excluded.ids;
    delete from people_daily where user_id = v_me and day < v_day - 30;
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', p.id, 'username', p.username, 'display_name', p.display_name, 'avatar_url', p.avatar_url,
             'interests', p.interests, 'common', public.people_common_for(v_me, p.id)) order by array_position(v_ids, p.id))
      from profiles p
     where p.id = any(v_ids) and not public.is_blocked(p.id)), '[]'::jsonb);
end $$;
revoke execute on function public.people_suggestions() from public, anon;
grant execute on function public.people_suggestions() to authenticated;

-- 5) Kein Tageslimit für High Fives (Belal 16.12.: nicht wie Swipen bei Dating-Apps).
--    Gegen Massen-Anstupsen bleibt nur das allgemeine Limit auf follows (daily_limit).
drop trigger if exists high_five_limit on public.follows;
drop function if exists public.high_five_limit();
