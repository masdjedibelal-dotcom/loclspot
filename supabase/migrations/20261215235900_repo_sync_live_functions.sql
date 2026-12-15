-- Abgleich Repo <-> Live (Abschlussprüfung 15.12.): Diese Funktionen liefen
-- live schon (über Migrationen, die nie als Datei im Repo landeten:
-- community_spots_rpc, share_meetup, push_notifications, meetups_gesuche_…).
-- Inhalt 1:1 vom Live-Stand übernommen, damit ein neues Projekt aus dem Repo
-- vollständig entsteht. Live nichts zu tun (create or replace, gleicher Text).

create or replace function public._nn(t text)
 returns text language sql immutable
as $function$ select regexp_replace(lower(coalesce(t,'')),'[^a-z0-9äöüß]','','g') $function$;

-- Gruppen, deren Mitglieder oft an einem Ort sind (Spot-Seite) und Orte einer Gruppe.
create or replace function public.spot_groups(p_spot uuid)
 returns table(group_id uuid, members integer)
 language sql stable security definer set search_path to 'public'
as $function$
  select gm.group_id, count(distinct v.user_id)::int
  from spot_visits v
  join group_members gm on gm.user_id = v.user_id
  join groups g on g.id = gm.group_id and g.is_public
  where v.spot_id = p_spot
    and coalesce(v.last_visit_at, v.checked_in_at) > now() - interval '90 days'
  group by gm.group_id
  having count(distinct v.user_id) >= 2
  order by 2 desc
  limit 3;
$function$;

create or replace function public.group_spots(p_group uuid)
 returns table(spot_id uuid, members integer)
 language sql stable security definer set search_path to 'public'
as $function$
  select v.spot_id, count(distinct v.user_id)::int
  from spot_visits v
  join group_members gm on gm.user_id = v.user_id and gm.group_id = p_group
  join groups g on g.id = p_group and g.is_public
  where coalesce(v.last_visit_at, v.checked_in_at) > now() - interval '90 days'
  group by v.spot_id
  having count(distinct v.user_id) >= 2
  order by 2 desc
  limit 12;
$function$;

-- Teilen-Link /a/{id} auf der Website (anon).
create or replace function public.share_meetup(p_id uuid)
 returns table(activity text, starts_at timestamp with time zone, note text, image_url text, spots_needed smallint, going integer, host_name text, group_name text, city text)
 language sql stable security definer set search_path to 'public'
as $function$
  select m.activity,
         m.starts_at,
         m.note,
         m.image_url,
         m.spots_needed,
         (select count(*)::int from public.meetup_joins j where j.meetup_id = m.id and j.status = 'going'),
         split_part(coalesce(nullif(trim(p.display_name), ''), p.username), ' ', 1),
         g.name,
         nullif(s.city, '')
    from public.meetups m
    join public.profiles p on p.id = m.host_id
    left join public.groups g on g.id = m.group_id
    left join public.spots s on s.id = m.spot_id
   where m.id = p_id
     and m.expires_at > now()
     and (m.group_id is null or (g.is_public and not coalesce(g.women_only, false)));
$function$;

-- Ablauf einer Aktivität: 3 Std. nach Start, ohne Zeit höchstens 7 Tage.
create or replace function public.meetups_set_expiry()
 returns trigger language plpgsql set search_path to 'public'
as $function$
begin
  if new.starts_at is not null then
    new.expires_at := new.starts_at + interval '3 hours';
  elsif new.expires_at is null or new.expires_at > now() + interval '7 days' then
    new.expires_at := now() + interval '7 days';
  end if;
  return new;
end $function$;

drop trigger if exists meetups_expiry on public.meetups;
create trigger meetups_expiry before insert or update on public.meetups
  for each row execute function public.meetups_set_expiry();

-- Prüft das Geheimnis der Push-Webhooks (Vault).
create or replace function public.push_hook_ok(s text)
 returns boolean language sql security definer set search_path to 'public', 'vault'
as $function$
  select exists (select 1 from vault.decrypted_secrets where name = 'push_hook_secret' and decrypted_secret = s);
$function$;
revoke all on function public.push_hook_ok(text) from public, anon, authenticated;
