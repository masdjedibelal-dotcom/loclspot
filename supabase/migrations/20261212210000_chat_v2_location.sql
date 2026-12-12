-- Chat wie in Chat-Apps (Bearbeiten, Antworten, Chat-Einstellungen) und
-- freiwilliges "Standort mit Freunden teilen".

-- 1) Bearbeiten + Antworten -------------------------------------------------
alter table public.direct_messages add column if not exists edited_at timestamptz;
alter table public.direct_messages add column if not exists reply_to uuid references public.direct_messages(id) on delete set null;
alter table public.group_messages  add column if not exists edited_at timestamptz;
alter table public.group_messages  add column if not exists reply_to uuid references public.group_messages(id) on delete set null;

-- Absender dürfen ihre eigene Nachricht ändern (nur den Text, 15 Minuten lang).
create policy "dm eigene bearbeiten" on public.direct_messages
  for update using (sender_id = auth.uid()) with check (sender_id = auth.uid());
create policy "gruppe eigene bearbeiten" on public.group_messages
  for update using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Wächter: Absender ändert nur body (setzt edited_at), Empfänger nur read_at.
create or replace function public.dm_guard_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;  -- Service-Rolle
  if auth.uid() = old.sender_id and new.body is distinct from old.body then
    if old.created_at < now() - interval '15 minutes' then
      raise exception 'Nachrichten lassen sich nur 15 Minuten lang bearbeiten';
    end if;
    new.edited_at := now();
  else
    new.body := old.body;
    new.edited_at := old.edited_at;
  end if;
  if auth.uid() <> old.recipient_id then new.read_at := old.read_at; end if;
  new.sender_id := old.sender_id; new.recipient_id := old.recipient_id;
  new.created_at := old.created_at; new.reply_to := old.reply_to;
  new.image_path := old.image_path;
  return new;
end $$;
create trigger dm_guard_update before update on public.direct_messages
  for each row execute function public.dm_guard_update();

create or replace function public.gm_guard_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if new.body is distinct from old.body then
    if old.created_at < now() - interval '15 minutes' then
      raise exception 'Nachrichten lassen sich nur 15 Minuten lang bearbeiten';
    end if;
    new.edited_at := now();
  end if;
  new.user_id := old.user_id; new.group_id := old.group_id;
  new.created_at := old.created_at; new.reply_to := old.reply_to;
  new.image_path := old.image_path;
  return new;
end $$;
create trigger gm_guard_update before update on public.group_messages
  for each row execute function public.gm_guard_update();

-- 2) Eigene Chat-Einstellungen (nur für mich) --------------------------------
create table if not exists public.chat_prefs (
  user_id uuid not null references public.profiles(id) on delete cascade,
  partner_id uuid not null references public.profiles(id) on delete cascade,
  pinned boolean not null default false,
  muted_until timestamptz,
  hidden_before timestamptz,
  marked_unread boolean not null default false,
  primary key (user_id, partner_id)
);
alter table public.chat_prefs enable row level security;
create policy "chat_prefs eigene" on public.chat_prefs
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 3) Standort mit Freunden teilen (freiwillig) -------------------------------
create table if not exists public.friend_locations (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '3 hours'
);
alter table public.friend_locations enable row level security;
-- Sehen: nur ich selbst und Freunde (gegenseitig folgen).
create policy "friend_locations lesen" on public.friend_locations
  for select using (user_id = auth.uid() or public.is_friend(user_id));
create policy "friend_locations eigene schreiben" on public.friend_locations
  for insert with check (user_id = auth.uid());
create policy "friend_locations eigene ändern" on public.friend_locations
  for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "friend_locations eigene löschen" on public.friend_locations
  for delete using (user_id = auth.uid());

-- Grob runden (~1 km) und Ablauf setzen, egal was die App schickt.
create or replace function public.friend_location_round() returns trigger
language plpgsql set search_path = public as $$
begin
  new.lat := round(new.lat::numeric, 2)::double precision;
  new.lng := round(new.lng::numeric, 2)::double precision;
  new.updated_at := now();
  new.expires_at := now() + interval '3 hours';
  return new;
end $$;
create trigger friend_location_round before insert or update on public.friend_locations
  for each row execute function public.friend_location_round();

-- Abgelaufene Einträge stündlich löschen.
select cron.schedule('friend-locations-cleanup', '17 * * * *',
  $$delete from public.friend_locations where expires_at < now()$$);

-- Trigger-Funktionen nicht über die API aufrufbar machen.
revoke execute on function public.dm_guard_update() from public, anon, authenticated;
revoke execute on function public.gm_guard_update() from public, anon, authenticated;
revoke execute on function public.friend_location_round() from public, anon, authenticated;
