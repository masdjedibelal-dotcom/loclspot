-- Sicherheits-Review 12.12. (Doc "dale: Sicherheits- und Grenzfall-Review"):
-- rote Funde 1+2, gelbe Funde 6-9 und 11-15, Grenzfälle.
-- Service-Rolle (Edge Functions, Demo) erkennt man an auth.uid() is null.

-- ================================================================ 1. Chat-Fotos
drop policy if exists "chat lesen" on storage.objects;
create policy "chat lesen" on storage.objects for select to authenticated using (
  bucket_id = 'chat' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.direct_messages d
               where d.image_path = storage.objects.name
                 and (d.sender_id = auth.uid() or d.recipient_id = auth.uid())
                 and not public.is_blocked(case when d.sender_id = auth.uid() then d.recipient_id else d.sender_id end))
    or exists (select 1 from public.group_messages g
               where g.image_path = storage.objects.name and public.is_group_member(g.group_id))
  )
);

-- ================================================================ 6. Moment-Dateien
drop policy if exists moments_media_read on storage.objects;
create policy moments_media_read on storage.objects for select to authenticated using (
  bucket_id = 'moments' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.moments m
               where m.media_path = storage.objects.name and m.expires_at > now()
                 and not public.is_blocked(m.author_id) and not public.is_hidden('moment', m.id))
  )
);

-- ================================================================ 2. Blockieren beendet Freundschaft
create or replace function public.is_friend(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.follows a
                 join public.follows b on b.follower_id = a.followee_id and b.followee_id = a.follower_id
                 where a.follower_id = auth.uid() and a.followee_id = other)
     and not public.is_blocked(other);
$$;

create or replace function public.blocks_cut_follows() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from public.follows
   where (follower_id = new.blocker_id and followee_id = new.blocked_id)
      or (follower_id = new.blocked_id and followee_id = new.blocker_id);
  return new;
end $$;
revoke execute on function public.blocks_cut_follows() from public, anon, authenticated;
drop trigger if exists blocks_cut_follows on public.blocks;
create trigger blocks_cut_follows after insert on public.blocks for each row execute function public.blocks_cut_follows();

-- Follows gibt es nur noch unter Angemeldeten, nie bei Blockierung.
drop policy if exists follows_write on public.follows;
create policy follows_write on public.follows for insert to authenticated
  with check (follower_id = auth.uid() and follower_id <> followee_id and not public.is_blocked(followee_id));
drop policy if exists follows_read on public.follows;
create policy follows_read on public.follows for select to authenticated
  using (not public.is_blocked(follower_id) and not public.is_blocked(followee_id));

-- Standort: Ablaufzeit auch beim Lesen prüfen.
drop policy if exists "friend_locations lesen" on public.friend_locations;
create policy "friend_locations lesen" on public.friend_locations for select to authenticated
  using (user_id = auth.uid() or (expires_at > now() and public.is_friend(user_id)));

-- Fragen und Antworten am Spot: Blockierte ausblenden.
drop policy if exists "fragen lesen" on public.spot_questions;
create policy "fragen lesen" on public.spot_questions for select to authenticated using (not public.is_blocked(user_id));
drop policy if exists "antworten lesen" on public.spot_answers;
create policy "antworten lesen" on public.spot_answers for select to authenticated using (not public.is_blocked(user_id));

-- ================================================================ 7. Kein Auslesen ohne Login
drop policy if exists members_read on public.group_members;
create policy members_read on public.group_members for select to authenticated using (
  not public.is_blocked(user_id)
  and exists (select 1 from public.groups g where g.id = group_members.group_id and (g.is_public or public.is_group_member(g.id)))
);
drop policy if exists attendees_read on public.event_attendees;
create policy attendees_read on public.event_attendees for select to authenticated using (
  user_id = auth.uid()
  or (not public.is_blocked(user_id) and exists (select 1 from public.events e where e.id = event_attendees.event_id))
);
revoke execute on function public.spot_recommendations(uuid, uuid[]) from public, anon;
revoke execute on function public.spot_live_stats(uuid[]) from public, anon;
grant execute on function public.spot_recommendations(uuid, uuid[]) to authenticated, service_role;
grant execute on function public.spot_live_stats(uuid[]) to authenticated, service_role;

-- ================================================================ 8. Aktivitäten privater Gruppen
drop policy if exists meetups_read on public.meetups;
create policy meetups_read on public.meetups for select to authenticated using (
  host_id = auth.uid()
  or (expires_at > now() and not public.is_blocked(host_id) and not public.is_hidden('meetup', id)
      and (group_id is null or exists (select 1 from public.groups g where g.id = meetups.group_id and (g.is_public or public.is_group_member(g.id)))))
);
-- Zusagen nur zu laufenden, sichtbaren Aktivitäten.
drop policy if exists meetup_joins_insert on public.meetup_joins;
create policy meetup_joins_insert on public.meetup_joins for insert to authenticated with check (
  user_id = auth.uid() and public.is_adult()
  and exists (select 1 from public.meetups m where m.id = meetup_joins.meetup_id and m.expires_at > now())
);

-- ================================================================ 9. Tageslimits gegen Spam
create or replace function public.daily_limit() returns trigger
language plpgsql security definer set search_path = public as $$
declare col text := tg_argv[0]; lim int := tg_argv[1]::int; n int;
begin
  if auth.uid() is null then return new; end if;
  execute format('select count(*) from %I.%I where %I = $1 and created_at > now() - interval ''1 day''',
                 tg_table_schema, tg_table_name, col) into n using auth.uid();
  if n >= lim then raise exception 'limit_%', tg_table_name using errcode = 'P0001'; end if;
  return new;
end $$;
revoke execute on function public.daily_limit() from public, anon, authenticated;

drop trigger if exists limit_groups on public.groups;
create trigger limit_groups before insert on public.groups for each row execute function public.daily_limit('owner_id', '5');
drop trigger if exists limit_meetups on public.meetups;
create trigger limit_meetups before insert on public.meetups for each row execute function public.daily_limit('host_id', '10');
drop trigger if exists limit_events on public.events;
create trigger limit_events before insert on public.events for each row execute function public.daily_limit('host_id', '10');
drop trigger if exists limit_follows on public.follows;
create trigger limit_follows before insert on public.follows for each row execute function public.daily_limit('follower_id', '200');
drop trigger if exists limit_group_messages on public.group_messages;
create trigger limit_group_messages before insert on public.group_messages for each row execute function public.daily_limit('user_id', '500');
drop trigger if exists limit_direct_messages on public.direct_messages;
create trigger limit_direct_messages before insert on public.direct_messages for each row execute function public.daily_limit('sender_id', '1000');

-- Neue Nachrichtenanfragen (an Leute, die einem nicht folgen und nie geschrieben haben): max 20 pro Tag.
create or replace function public.dm_request_limit() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then return new; end if;
  if exists (select 1 from follows where follower_id = new.recipient_id and followee_id = new.sender_id)
     or exists (select 1 from direct_messages where sender_id = new.recipient_id and recipient_id = new.sender_id)
     or exists (select 1 from direct_messages where sender_id = new.sender_id and recipient_id = new.recipient_id) then
    return new;
  end if;
  select count(distinct d.recipient_id) into n from direct_messages d
   where d.sender_id = new.sender_id and d.created_at > now() - interval '1 day'
     and not exists (select 1 from follows f where f.follower_id = d.recipient_id and f.followee_id = d.sender_id)
     and not exists (select 1 from direct_messages r where r.sender_id = d.recipient_id and r.recipient_id = d.sender_id);
  if n >= 20 then raise exception 'limit_dm_requests' using errcode = 'P0001'; end if;
  return new;
end $$;
revoke execute on function public.dm_request_limit() from public, anon, authenticated;
drop trigger if exists dm_request_limit on public.direct_messages;
create trigger dm_request_limit before insert on public.direct_messages for each row execute function public.dm_request_limit();

-- Gruppen-Admins dürfen fremde Nachrichten in ihrer Gruppe löschen (Moderation).
drop policy if exists "admin loescht" on public.group_messages;
create policy "admin loescht" on public.group_messages for delete to authenticated using (public.is_group_host(group_id));

-- ================================================================ 11. Nur eigene Bild-Links
create or replace function public.url_ok(u text) returns boolean
language sql immutable set search_path = public as $$
  select u is null or u = '' or u ~ '^https://(udawplxnzxhichyrjtii\.supabase\.co/storage/v1/object/public/|upload\.wikimedia\.org/|thumb\.wikimedia\.org/|api\.dicebear\.com/|lh3\.googleusercontent\.com/)';
$$;

create or replace function public.media_urls_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare e jsonb;
begin
  if auth.uid() is null then return new; end if;
  if tg_table_name = 'profiles' then
    if not public.url_ok(new.avatar_url) then raise exception 'bad_url'; end if;
  elsif tg_table_name in ('lists', 'groups') then
    if not public.url_ok(new.cover_url) then raise exception 'bad_url'; end if;
  elsif tg_table_name = 'list_spots' then
    if not public.url_ok(new.media_url) then raise exception 'bad_url'; end if;
    if new.media is not null and jsonb_typeof(new.media) = 'array' then
      for e in select * from jsonb_array_elements(new.media) loop
        if not public.url_ok(e->>'url') then raise exception 'bad_url'; end if;
      end loop;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.media_urls_guard() from public, anon, authenticated;
drop trigger if exists urls_profiles on public.profiles;
create trigger urls_profiles before insert or update of avatar_url on public.profiles for each row execute function public.media_urls_guard();
drop trigger if exists urls_lists on public.lists;
create trigger urls_lists before insert or update of cover_url on public.lists for each row execute function public.media_urls_guard();
drop trigger if exists urls_groups on public.groups;
create trigger urls_groups before insert or update of cover_url on public.groups for each row execute function public.media_urls_guard();
drop trigger if exists urls_list_spots on public.list_spots;
create trigger urls_list_spots before insert or update of media_url, media on public.list_spots for each row execute function public.media_urls_guard();

-- ================================================================ 12. Meldungen: nur Konten älter als 7 Tage zählen
create or replace function public.is_hidden(kind text, target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select count(distinct r.reporter_id) >= 3 from public.reports r
  join public.profiles p on p.id = r.reporter_id and p.created_at < now() - interval '7 days'
  where r.target_type = kind and r.target_id = target and r.status = 'open';
$$;

-- Wer neue Meldungen per Push bekommt (Belal trägt sich ein).
create table if not exists public.app_admins (user_id uuid primary key references public.profiles(id) on delete cascade);
alter table public.app_admins enable row level security;
drop trigger if exists push_reports on public.reports;
create trigger push_reports after insert on public.reports for each row execute function public.push_enqueue();

-- ================================================================ 13. "Vor Ort" nicht fälschbar
drop policy if exists spots_insert on public.spots; -- Spots legen nur noch die Edge Functions an
create or replace function public.visits_server_time() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then new.checked_in_at := now(); end if;
  return new;
end $$;
revoke execute on function public.visits_server_time() from public, anon, authenticated;
drop trigger if exists visits_server_time on public.spot_visits;
create trigger visits_server_time before insert or update of checked_in_at on public.spot_visits for each row execute function public.visits_server_time();

-- ================================================================ 14. Abzeichen und Anzeigenamen
create or replace function public.profiles_flags_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare n text;
begin
  if auth.uid() is null then return new; end if;
  if tg_op = 'UPDATE' then
    new.is_creator := old.is_creator;
    new.is_demo := old.is_demo;
  else
    new.is_creator := false;
    new.is_demo := false;
  end if;
  if tg_op = 'UPDATE' and new.display_name is not distinct from old.display_name then return new; end if;
  n := lower(regexp_replace(coalesce(new.display_name, ''), '[^[:alnum:]]', '', 'g'));
  if n in ('dale', 'daleapp', 'admin', 'administrator', 'support', 'offiziell', 'official', 'moderator', 'mod', 'team', 'system')
     or n ~ '^dale(team|support|offiziell|official|admin|app)' or n ~ '(team|support|admin)dale$' then
    raise exception 'name_reserved';
  end if;
  return new;
end $$;
revoke execute on function public.profiles_flags_guard() from public, anon, authenticated;
drop trigger if exists profiles_flags_guard on public.profiles;
create trigger profiles_flags_guard before insert or update on public.profiles for each row execute function public.profiles_flags_guard();

-- ================================================================ 15. Speicher: Profilbilder nur Fotos, Listen-Medien eigener Bucket
update storage.buckets set file_size_limit = 5242880, allowed_mime_types = array['image/jpeg','image/png','image/heic','image/webp'] where id = 'avatars';
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media', 'media', true, 31457280, array['image/jpeg','image/png','image/heic','image/webp','video/mp4','video/quicktime'])
on conflict (id) do nothing;
drop policy if exists media_upload on storage.objects;
create policy media_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists media_update on storage.objects;
create policy media_update on storage.objects for update to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists media_delete on storage.objects;
create policy media_delete on storage.objects for delete to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

-- ================================================================ Grenzfall: Gründer löscht Konto
-- Gruppe geht an den ältesten Admin, sonst das älteste Mitglied; leere Gruppen werden gelöscht.
create or replace function public.groups_owner_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.owner_id <> old.owner_id and coalesce(current_setting('dale.owner_handover', true), '') <> 'on' then
    raise exception 'Gründer ist unveränderlich';
  end if;
  return new;
end $$;

create or replace function public.group_handover(p_group uuid, p_new uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('dale.owner_handover', 'on', true);
  update public.group_members set role = 'host' where group_id = p_group and user_id = p_new;
  update public.groups set owner_id = p_new where id = p_group;
  perform set_config('dale.owner_handover', '', true);
end $$;
revoke execute on function public.group_handover(uuid, uuid) from public, anon, authenticated;

create or replace function public.profiles_handover_groups() returns trigger
language plpgsql security definer set search_path = public as $$
declare g record; nxt uuid;
begin
  for g in select id from public.groups where owner_id = old.id loop
    select m.user_id into nxt from public.group_members m
     where m.group_id = g.id and m.user_id <> old.id
     order by (m.role = 'host') desc, m.joined_at asc nulls last limit 1;
    if nxt is not null then perform public.group_handover(g.id, nxt); end if;
  end loop;
  return old;
end $$;
revoke execute on function public.profiles_handover_groups() from public, anon, authenticated;
drop trigger if exists profiles_handover_groups on public.profiles;
create trigger profiles_handover_groups before delete on public.profiles for each row execute function public.profiles_handover_groups();

-- Gründer kann die Gruppe selbst an ein Mitglied übergeben.
create or replace function public.transfer_group(p_group uuid, p_new uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.groups where id = p_group and owner_id = auth.uid()) then
    raise exception 'Nur der Gründer kann übergeben';
  end if;
  if not exists (select 1 from public.group_members where group_id = p_group and user_id = p_new) then
    raise exception 'Nur an Mitglieder';
  end if;
  perform public.group_handover(p_group, p_new);
end $$;
revoke execute on function public.transfer_group(uuid, uuid) from public, anon;
grant execute on function public.transfer_group(uuid, uuid) to authenticated;

-- ================================================================ Grenzfall: Event-Kapazität
create or replace function public.event_capacity_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare cap int; n int;
begin
  if new.status <> 'going' then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'going' then return new; end if;
  select capacity into cap from public.events where id = new.event_id;
  if cap is null then return new; end if;
  select count(*) into n from public.event_attendees where event_id = new.event_id and status = 'going' and user_id <> new.user_id;
  if n >= cap then raise exception 'event_full' using errcode = 'P0001'; end if;
  return new;
end $$;
revoke execute on function public.event_capacity_guard() from public, anon, authenticated;
drop trigger if exists event_capacity_guard on public.event_attendees;
create trigger event_capacity_guard before insert or update of status on public.event_attendees for each row execute function public.event_capacity_guard();
