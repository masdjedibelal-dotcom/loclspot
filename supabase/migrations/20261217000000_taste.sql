-- Personalisierung (Belal 16.12.: "viel mehr individualisieren, Algorithmen
-- und Scoring einbauen"). Konzept: https://claude.ai/artifact/8LJTwWVh1f3o8KurtX8mxH
--
-- Ein Geschmacksprofil je Person, nur für sie selbst lesbar. Es wird aus dem
-- gerechnet, was ohnehin gespeichert ist (Gespeichertes, Besuche, Momente,
-- Event-Zusagen, Aktivitäten, gespeicherte Listen, Lieblingsspots, "Nicht mein
-- Ding"). Handlungen verblassen langsam (Halbwertszeit 45 Tage), Lieblingsspots
-- nicht. Den Score rechnet die App (lib/app/data/scoring.dart); der Server
-- nutzt das Profil für Push und People-Vorschläge.
--
-- Ohne diese Migration läuft die App wie vorher (Profil fehlt = neutral).

-- 1) Schalter und Onboarding-Angaben
alter table public.user_settings add column if not exists personalize boolean not null default true;
alter table public.user_settings add column if not exists taste jsonb not null default '{}'::jsonb;
-- "Zurücksetzen": Signale davor zählen nicht mehr.
alter table public.user_settings add column if not exists taste_reset_at timestamptz;

-- 2) "Nicht mein Ding" (lang drücken auf eine Karte)
create table if not exists public.spot_dismiss (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  spot_id uuid not null references public.spots(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, spot_id)
);
alter table public.spot_dismiss enable row level security;
drop policy if exists spot_dismiss_own on public.spot_dismiss;
create policy spot_dismiss_own on public.spot_dismiss for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.spot_dismiss_limit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from spot_dismiss where user_id = new.user_id) >= 500 then
    delete from spot_dismiss where user_id = new.user_id
      and spot_id in (select spot_id from spot_dismiss where user_id = new.user_id order by created_at limit 50);
  end if;
  return new;
end $$;
revoke execute on function public.spot_dismiss_limit() from public, anon, authenticated;
drop trigger if exists spot_dismiss_limit on public.spot_dismiss;
create trigger spot_dismiss_limit before insert on public.spot_dismiss for each row execute function public.spot_dismiss_limit();

-- 3) Das Profil (Zwischenspeicher, nur eigene Zeile lesbar, geschrieben nur von my_taste)
create table if not exists public.taste_profile (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  profile jsonb not null default '{}'::jsonb,
  -- Für den Server (Push, People): Summen je Kategorie und je Unterart.
  cats jsonb not null default '{}'::jsonb,
  subs jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.taste_profile enable row level security;
drop policy if exists taste_profile_own on public.taste_profile;
create policy taste_profile_own on public.taste_profile for select to authenticated using (user_id = auth.uid());

-- Halbwertszeit 45 Tage.
create or replace function public.taste_decay(t timestamptz) returns double precision
language sql stable as $$ select power(0.5, greatest(0, extract(epoch from (now() - coalesce(t, now()))) / 86400.0 / 45.0)) $$;

-- Unterart wie tasteSub() in lib/app/data/scoring.dart (Küchen zusammengefasst),
-- damit "Pizzeria" und "Italienisches Restaurant" als gleich zählen.
create or replace function public.taste_sub(p_kind text, p_label text) returns text
language sql immutable as $$
  select case
    when t ~ '(restaurant|pizz|imbiss|kebab|döner|food|diner|sushi|ramen|bistro)' then case
      when t ~ '(vegan|vegetar|veggie)' then 'veggie'
      when t ~ '(ital|pizz)' then 'italienisch'
      when t ~ '(bayer|bavar|deutsch|german|österreich|austrian|regional|wirtshaus)' then 'bayerisch'
      when t ~ '(asia|vietnam|thai|japan|sushi|chines|korea|ramen)' then 'asiatisch'
      when t ~ 'indi[as]' then 'indisch'
      when t ~ '(türk|turk|griech|greek|liban|leban|persi|orient|middle_eastern|arab|kebab|döner|doner|mediterr|israel|syr)' then 'orientalisch'
      when t ~ '(burger|steak|american|amerikan)' then 'burger'
      when t ~ '(franz|french)' then 'franzoesisch'
      when t ~ '(spani|mexi|latin|peru|tapas)' then 'latino'
      else 'restaurant' end
    when t ~ '(\msee\M|lake|badesee|beach|strand|public_bath|swimming|schwimm|freibad)' then 'baden'
    when t ~ '(beer_garden|biergarten)' then 'biergarten'
    when t ~ '(park|garden|garten)' then 'park'
    when t ~ 'museum' then 'museum'
    when t ~ '(gallery|galerie)' then 'galerie'
    when t ~ '(theater|theatre|opera|comedy|concert|philharmon|kabarett)' then 'buehne'
    when t ~ '(movie|kino)' then 'kino'
    when t ~ '(night_club|club|dance)' then 'club'
    when t ~ '(cocktail|wine|wein|lounge)' then 'cocktail'
    when t ~ '(pub|kneipe|brewpub|irish)' then 'kneipe'
    when t ~ '\mbar\M' then 'bar'
    when t ~ '(bakery|bäcker|konditor)' then 'baeckerei'
    when t ~ '(ice_cream|eis)' then 'eis'
    when t ~ '(coffee|café|cafe|kaffee|rösterei|brunch|breakfast)' then 'cafe'
    when t ~ '(climbing|boulder|kletter)' then 'bouldern'
    when t ~ '(gym|fitness|yoga)' then 'fitness'
    when t ~ '(sauna|spa|wellness)' then 'sauna'
    else nullif(lower(coalesce(p_kind, '')), '') end
  from (select lower(coalesce(p_kind, '') || ' ' || coalesce(p_label, '')) t) x
$$;

-- Alle Signale einer Person je Spot (Gewicht schon verblasst).
create or replace function public.taste_signals(p_user uuid)
returns table (spot_id uuid, w double precision)
language sql stable security definer set search_path = public as $$
  with r as (select coalesce((select taste_reset_at from user_settings where user_id = p_user), '-infinity'::timestamptz) t)
  select spot_id, sum(w) from (
    select spot_id, 3 * taste_decay(created_at) w from spot_saves, r where user_id = p_user and created_at > r.t
    union all select spot_id, 2 * taste_decay(last_visit_at) from spot_visits, r where user_id = p_user and last_visit_at > r.t
    union all select spot_id, 3 * taste_decay(created_at) from moments, r where author_id = p_user and created_at > greatest(r.t, now() - interval '180 days')
    union all select e.spot_id, (case when a.status = 'going' then 3 else 1.5 end) * taste_decay(a.created_at)
      from event_attendees a join events e on e.id = a.event_id, r where a.user_id = p_user and a.created_at > r.t
    union all select m.spot_id, (case when j.status = 'going' then 3 else 1 end) * taste_decay(j.created_at)
      from meetup_joins j join meetups m on m.id = j.meetup_id, r where j.user_id = p_user and m.spot_id is not null and j.created_at > r.t
    union all select spot_id, case when kind = 'been' then 4 else 2 end from fav_spots, r where user_id = p_user and created_at > r.t
    union all select ls.spot_id, 3.0 / greatest(5, (select count(*) from list_spots x where x.list_id = f.list_id)) * taste_decay(f.created_at)
      from list_follows f join list_spots ls on ls.list_id = f.list_id, r where f.user_id = p_user and f.created_at > r.t
    union all select spot_id, -4 * taste_decay(created_at) from spot_dismiss where user_id = p_user
  ) z group by spot_id
$$;
revoke execute on function public.taste_signals(uuid) from public, anon, authenticated;

create or replace function public.taste_build(p_user uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_profile jsonb;
  v_cats jsonb;
  v_subs jsonb;
begin
  with sig as (select * from taste_signals(p_user)),
  sp as (
    select s.id, s.category c, s.kind k, s.kind_label l, s.district d, sig.w
      from sig join spots s on s.id = sig.spot_id
     where s.category is not null
  )
  select
    jsonb_build_object(
      'at', now(),
      'n', (select count(*) from sp),
      'spots', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'c', c, 'k', k, 'l', l, 'd', d, 'w', round(w::numeric, 2)))
                           from (select * from sp order by abs(w) desc limit 250) t), '[]'::jsonb),
      'want', coalesce((select jsonb_agg(spot_id) from fav_spots where user_id = p_user and kind = 'want'), '[]'::jsonb),
      'been', coalesce((select jsonb_agg(spot_id) from fav_spots where user_id = p_user and kind = 'been'), '[]'::jsonb),
      'dismissed', coalesce((select jsonb_agg(spot_id) from spot_dismiss where user_id = p_user), '[]'::jsonb),
      -- Event-Arten rechnet die App aus Titel und Kategorie (wie EventKind.of).
      'events', coalesce((select jsonb_agg(jsonb_build_object('t', e.title, 'c', e.category,
                            'w', round(((case when a.status = 'going' then 3 else 1.5 end) * taste_decay(a.created_at))::numeric, 2)))
                            from (select * from event_attendees where user_id = p_user order by created_at desc limit 80) a
                            join events e on e.id = a.event_id), '[]'::jsonb),
      'groups', coalesce((select jsonb_agg(jsonb_build_object('n', g.name, 'a', left(coalesce(g.about, ''), 200)))
                            from group_members m join groups g on g.id = m.group_id where m.user_id = p_user), '[]'::jsonb),
      'taste', coalesce((select taste from user_settings where user_id = p_user), '{}'::jsonb)
    ),
    coalesce((select jsonb_object_agg(c, round(t::numeric, 2)) from (select c, sum(w) t from sp group by c) x), '{}'::jsonb),
    coalesce((select jsonb_object_agg(l, round(t::numeric, 2)) from (select taste_sub(k, l) l, sum(w) t from sp where taste_sub(k, l) is not null group by 1) x), '{}'::jsonb)
  into v_profile, v_cats, v_subs;

  insert into taste_profile (user_id, profile, cats, subs, updated_at)
  values (p_user, v_profile, v_cats, v_subs, now())
  on conflict (user_id) do update set profile = excluded.profile, cats = excluded.cats, subs = excluded.subs, updated_at = now();
  return v_profile;
end $$;
revoke execute on function public.taste_build(uuid) from public, anon, authenticated;

-- Für die App: eigenes Profil, höchstens alle 10 Minuten neu gerechnet
-- (p_force nach einer Handlung). Schalter aus: Profil weg, Antwort {off: true}.
create or replace function public.my_taste(p_force boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_me uuid := auth.uid();
  v_row taste_profile%rowtype;
begin
  if v_me is null then return null; end if;
  if not coalesce((select personalize from user_settings where user_id = v_me), true) then
    delete from taste_profile where user_id = v_me;
    return jsonb_build_object('off', true);
  end if;
  select * into v_row from taste_profile where user_id = v_me;
  if found and not p_force and v_row.updated_at > now() - interval '10 minutes' then
    return v_row.profile;
  end if;
  return taste_build(v_me);
end $$;
revoke execute on function public.my_taste(boolean) from public, anon;
grant execute on function public.my_taste(boolean) to authenticated;

-- "Zurücksetzen" in den Einstellungen: Profil, "Nicht mein Ding" und
-- Onboarding-Geschmack löschen. Gespeichertes, Besuche usw. bleiben (die
-- gehören zu anderen Funktionen), zählen fürs Profil aber erst ab jetzt.
create or replace function public.reset_taste() returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_me uuid := auth.uid();
begin
  if v_me is null then return; end if;
  delete from spot_dismiss where user_id = v_me;
  delete from taste_profile where user_id = v_me;
  insert into user_settings (user_id, taste, taste_reset_at) values (v_me, '{}'::jsonb, now())
  on conflict (user_id) do update set taste = '{}'::jsonb, taste_reset_at = now();
end $$;
revoke execute on function public.reset_taste() from public, anon;
grant execute on function public.reset_taste() to authenticated;

-- Geschmacksähnlichkeit zweier Personen 0..1 (Kosinus über Unterarten, nur
-- positive Werte). Nur für People-Vorschläge auf dem Server, nie angezeigt.
create or replace function public.taste_similarity(a uuid, b uuid) returns double precision
language sql stable security definer set search_path = public as $$
  with x as (select key, value::text::double precision v from taste_profile t, jsonb_each(t.subs) where t.user_id = a),
       y as (select key, value::text::double precision v from taste_profile t, jsonb_each(t.subs) where t.user_id = b)
  select coalesce(
    (select sum(x.v * y.v) from x join y using (key) where x.v > 0 and y.v > 0)
    / nullif(sqrt((select sum(v * v) from x where v > 0)) * sqrt((select sum(v * v) from y where v > 0)), 0), 0)
$$;
revoke execute on function public.taste_similarity(uuid, uuid) from public, anon, authenticated;

-- 4) People-Vorschläge: Geschmack als zusätzlicher Baustein (sonst unverändert aus 20261216210000_people.sql).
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
      select id, gender, mutual_n * 3 + spot_n * 2 + event_n * 2 + group_n + int_n + age_ok - least(unanswered, 10) * 0.6 + random() * 0.8
             -- Personalisierung (16.12.): ähnlicher Geschmack zählt etwa wie ein gemeinsamer Spot.
             + public.taste_similarity(v_me, id) * 2.5 as score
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
