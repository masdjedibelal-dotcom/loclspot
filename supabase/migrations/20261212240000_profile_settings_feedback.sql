-- Profil & Einstellungen (12.12. abends): Nutzernamen-Regeln, Privatsphäre-Schalter,
-- Push-Kategorien, Problem melden.

-- 1) Nutzernamen: 3–20 Zeichen, a–z 0–9 . _, kein Punkt am Rand.
--    Bestehende längere Namen bleiben gültig (not valid), neue müssen passen.
alter table public.profiles drop constraint if exists profiles_username_check;
alter table public.profiles add constraint profiles_username_check
  check (username ~ '^[a-z0-9_](?:[a-z0-9_.]{1,18})[a-z0-9_]$') not valid;
alter table public.profiles add column if not exists username_changed_at timestamptz;

-- Alte Namen bleiben 14 Tage gesperrt (nach Änderung oder Kontolöschung).
create table if not exists public.username_holds (
  username text primary key,
  user_id uuid,
  held_until timestamptz not null
);
alter table public.username_holds enable row level security; -- keine Policies: nur über Funktionen

create or replace function public.username_problem(p_name text, p_user uuid default auth.uid())
returns text language plpgsql stable security definer set search_path = public as $$
declare n text := lower(trim(p_name));
begin
  if n !~ '^[a-z0-9_](?:[a-z0-9_.]{1,18})[a-z0-9_]$' then return 'invalid'; end if;
  if n ~ '^(dale|daleapp|getdale|admin|administrator|support|help|hilfe|official|offiziell|team|staff|mod|moderator|system|root|info|kontakt|contact|security|privacy|datenschutz|impressum|api|www|app|null|undefined|me|ich|locl)$'
     or n ~ '^(dale|admin|support|official)[._]' or n ~ '[._](dale|official|support)$' then return 'reserved'; end if;
  if n ~ '(fick|fotze|hure|wichser|arschloch|hitler|nazi|fuck|shit|bitch|cunt|nigg|faggot|schwuchtel|spast|missgeburt|porn|sex)' then return 'blocked'; end if;
  if exists (select 1 from profiles where username = n and id is distinct from p_user) then return 'taken'; end if;
  if exists (select 1 from username_holds where username = n and held_until > now() and user_id is distinct from p_user) then return 'held'; end if;
  return null;
end $$;
revoke execute on function public.username_problem(text, uuid) from public, anon;
grant execute on function public.username_problem(text, uuid) to authenticated;

-- Für die Live-Prüfung in der App: 'ok' oder Grund.
create or replace function public.username_check(p_name text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(public.username_problem(p_name, auth.uid()), 'ok');
$$;
revoke execute on function public.username_check(text) from public, anon;
grant execute on function public.username_check(text) to authenticated;

create or replace function public.profiles_username_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare p text;
begin
  if tg_op = 'DELETE' then
    if old.username is not null then
      insert into username_holds values (old.username, null, now() + interval '14 days')
      on conflict (username) do update set user_id = null, held_until = excluded.held_until;
    end if;
    return old;
  end if;
  if new.username is not distinct from old.username then return new; end if;
  -- Service-Rolle (Demo-Bots) ohne Prüfung
  if auth.uid() is not null then
    if new.username is null then raise exception 'Nutzername ist Pflicht'; end if;
    p := public.username_problem(new.username, new.id);
    if p is not null then raise exception 'username_%', p; end if;
    if old.username is not null and old.username_changed_at > now() - interval '30 days' then
      raise exception 'username_wait';
    end if;
  end if;
  if old.username is not null then
    insert into username_holds values (old.username, old.id, now() + interval '14 days')
    on conflict (username) do update set user_id = old.id, held_until = excluded.held_until;
    new.username_changed_at := now();
  end if;
  return new;
end $$;
revoke execute on function public.profiles_username_guard() from public, anon, authenticated;
drop trigger if exists profiles_username_guard on public.profiles;
create trigger profiles_username_guard before update of username or delete on public.profiles
  for each row execute function public.profiles_username_guard();

-- 2) Eigene Einstellungen (privat, nur selbst lesbar).
create table if not exists public.user_settings (
  user_id uuid primary key references public.profiles(id) on delete cascade default auth.uid(),
  dm_from text not null default 'all' check (dm_from in ('all', 'friends')),
  push_prefs jsonb not null default '{}'::jsonb,
  -- Ruhezeit in Stunden (Ortszeit des Geräts), z. B. 23 bis 8; null = aus.
  quiet_start smallint check (quiet_start between 0 and 23),
  quiet_end smallint check (quiet_end between 0 and 23),
  tz_offset_min smallint not null default 60 check (tz_offset_min between -720 and 840),
  updated_at timestamptz not null default now()
);
alter table public.user_settings enable row level security;
create policy user_settings_own on public.user_settings for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.dm_allowed(p_recipient uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select dm_from from user_settings where user_id = p_recipient), 'all') = 'all'
      or public.is_friend(p_recipient);
$$;
revoke execute on function public.dm_allowed(uuid) from public, anon;
grant execute on function public.dm_allowed(uuid) to authenticated;

drop policy if exists "dm senden" on public.direct_messages;
create policy "dm senden" on public.direct_messages for insert to authenticated with check (
  sender_id = auth.uid()
  and public.is_adult()
  and not public.is_blocked(recipient_id)
  and public.dm_allowed(recipient_id)
  and (
    exists (select 1 from follows f where f.follower_id = direct_messages.recipient_id and f.followee_id = auth.uid())
    or exists (select 1 from direct_messages d where d.sender_id = direct_messages.recipient_id and d.recipient_id = auth.uid())
    or not exists (select 1 from direct_messages d where d.sender_id = auth.uid() and d.recipient_id = direct_messages.recipient_id)
  )
);

-- 3) Problem melden direkt in der App.
create table if not exists public.feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles(id) on delete set null default auth.uid(),
  topic text not null check (topic in ('bug', 'idea', 'content', 'other')),
  body text not null check (char_length(body) between 5 and 2000),
  app_version text check (char_length(app_version) <= 40),
  device text check (char_length(device) <= 80),
  created_at timestamptz not null default now()
);
alter table public.feedback enable row level security;
create policy feedback_insert on public.feedback for insert to authenticated
  with check (user_id = auth.uid());

-- Höchstens 10 Meldungen pro Tag und Person.
create or replace function public.feedback_limit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from feedback where user_id = new.user_id and created_at > now() - interval '1 day') >= 10 then
    raise exception 'feedback_limit';
  end if;
  return new;
end $$;
revoke execute on function public.feedback_limit() from public, anon, authenticated;
drop trigger if exists feedback_limit on public.feedback;
create trigger feedback_limit before insert on public.feedback for each row execute function public.feedback_limit();
