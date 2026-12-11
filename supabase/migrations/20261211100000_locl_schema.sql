-- locl: komplettes Schema für das neue Supabase-Projekt (udawplxnzxhichyrjtii).
-- Grundidee: Alles hängt an einem echten Ort (Spot).
--   Spot  -> Events, Momente (24h), Listen, Besuche/Empfehlungen
--   Gruppe -> Mitglieder, Events an Spots
--
-- Google-Regeln (Places API): dauerhaft nur google_place_id speichern.
-- Koordinaten dürfen höchstens 30 Tage zwischengespeichert werden
-- (location_cached_at). Name, Fotos, Bewertung, Öffnungszeiten lädt die App live.

-- (pg_trgm wird nicht gebraucht)

-- ───────────────────────── Profile ─────────────────────────
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique check (username ~ '^[a-z0-9_.]{3,24}$'),
  display_name text not null default '' check (char_length(display_name) <= 50),
  avatar_url text,
  bio text check (char_length(bio) <= 160),
  is_creator boolean not null default false,
  interests text[] not null default '{}',
  created_at timestamptz not null default now()
);

-- Profil automatisch bei Registrierung anlegen
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name, avatar_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', ''),
    new.raw_user_meta_data->>'avatar_url'
  )
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Folgen (einseitig, wie Instagram)
create table public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  followee_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followee_id),
  check (follower_id <> followee_id)
);
create index follows_followee_idx on public.follows(followee_id);

-- ───────────────────────── Spots ─────────────────────────
create table public.spots (
  id uuid primary key default gen_random_uuid(),
  google_place_id text unique not null,
  -- eigene, redaktionelle Daten (gehören uns)
  category text not null default 'other',      -- cafe, bar, food, outdoor, culture, nightlife, other
  mood text,                                    -- z. B. "gemütlich", "laut", "date"
  blurb text check (char_length(blurb) <= 280), -- eigene Kurzbeschreibung
  city text not null default 'München',
  -- Google-Koordinaten, max. 30 Tage gecacht
  lat double precision,
  lng double precision,
  location_cached_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index spots_city_cat_idx on public.spots(city, category);
create index spots_latlng_idx on public.spots(lat, lng);

-- "war hier" + Empfehlung
create table public.spot_visits (
  user_id uuid not null references public.profiles(id) on delete cascade,
  spot_id uuid not null references public.spots(id) on delete cascade,
  recommended boolean not null default false,
  quote text check (char_length(quote) <= 280),
  last_visit_at timestamptz not null default now(),
  primary key (user_id, spot_id)
);
create index spot_visits_spot_idx on public.spot_visits(spot_id);

create table public.spot_saves (
  user_id uuid not null references public.profiles(id) on delete cascade,
  spot_id uuid not null references public.spots(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, spot_id)
);

-- ───────────────────────── Listen ─────────────────────────
create table public.lists (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 60),
  description text check (char_length(description) <= 280),
  emoji text,
  is_public boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index lists_owner_idx on public.lists(owner_id);

create table public.list_spots (
  list_id uuid not null references public.lists(id) on delete cascade,
  spot_id uuid not null references public.spots(id) on delete cascade,
  position int not null default 0,
  note text check (char_length(note) <= 280),
  added_at timestamptz not null default now(),
  primary key (list_id, spot_id)
);

create table public.list_follows (
  user_id uuid not null references public.profiles(id) on delete cascade,
  list_id uuid not null references public.lists(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, list_id)
);

-- ───────────────────────── Gruppen ─────────────────────────
create table public.groups (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60),
  about text check (char_length(about) <= 500),
  cover_url text,
  city text not null default 'München',
  is_public boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.group_members (
  group_id uuid not null references public.groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('member', 'host')),
  joined_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index group_members_user_idx on public.group_members(user_id);

-- Gründer automatisch als Host eintragen
create function public.add_group_owner() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.group_members (group_id, user_id, role)
  values (new.id, new.owner_id, 'host') on conflict do nothing;
  return new;
end $$;
create trigger on_group_created after insert on public.groups
  for each row execute function public.add_group_owner();

create function public.is_group_member(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.group_members where group_id = g and user_id = auth.uid());
$$;

create function public.is_group_host(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.group_members
                 where group_id = g and user_id = auth.uid() and role = 'host');
$$;

-- ───────────────────────── Events ─────────────────────────
create table public.events (
  id uuid primary key default gen_random_uuid(),
  spot_id uuid not null references public.spots(id) on delete cascade,
  host_id uuid not null references public.profiles(id) on delete cascade,
  group_id uuid references public.groups(id) on delete set null,
  title text not null check (char_length(title) between 2 and 80),
  description text check (char_length(description) <= 1000),
  starts_at timestamptz not null,
  ends_at timestamptz,
  capacity int check (capacity > 0),
  is_public boolean not null default true,
  created_at timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at)
);
create index events_spot_idx on public.events(spot_id);
create index events_starts_idx on public.events(starts_at);
create index events_group_idx on public.events(group_id);

create table public.event_attendees (
  event_id uuid not null references public.events(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'going' check (status in ('going', 'interested')),
  created_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

-- ───────────────────────── Momente (24h, nur vor Ort) ─────────────────────────
create table public.moments (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  spot_id uuid not null references public.spots(id) on delete cascade,
  event_id uuid references public.events(id) on delete set null,
  media_path text not null,                      -- Pfad im Storage-Bucket "moments"
  media_type text not null check (media_type in ('image', 'video')),
  caption text check (char_length(caption) <= 200),
  -- Standort beim Posten; die App prüft den Abstand zum Spot (<= 150 m)
  posted_lat double precision not null,
  posted_lng double precision not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours'
);
create index moments_spot_live_idx on public.moments(spot_id, expires_at);
create index moments_author_idx on public.moments(author_id);

-- ───────────────────────── Moderation (App-Store-Pflicht) ─────────────────────────
create table public.blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id)
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('moment', 'profile', 'event', 'group', 'list')),
  target_id uuid not null,
  reason text not null check (char_length(reason) <= 500),
  status text not null default 'open' check (status in ('open', 'done')),
  created_at timestamptz not null default now()
);

create function public.is_blocked(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.blocks
                 where (blocker_id = auth.uid() and blocked_id = other)
                    or (blocker_id = other and blocked_id = auth.uid()));
$$;

-- ───────────────────────── Row Level Security ─────────────────────────
alter table public.profiles enable row level security;
alter table public.follows enable row level security;
alter table public.spots enable row level security;
alter table public.spot_visits enable row level security;
alter table public.spot_saves enable row level security;
alter table public.lists enable row level security;
alter table public.list_spots enable row level security;
alter table public.list_follows enable row level security;
alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.events enable row level security;
alter table public.event_attendees enable row level security;
alter table public.moments enable row level security;
alter table public.blocks enable row level security;
alter table public.reports enable row level security;

-- Profile: alle lesen, nur selbst ändern
create policy profiles_read on public.profiles for select using (true);
create policy profiles_update on public.profiles for update using (id = auth.uid());

-- Folgen
create policy follows_read on public.follows for select using (true);
create policy follows_write on public.follows for insert with check (follower_id = auth.uid());
create policy follows_delete on public.follows for delete using (follower_id = auth.uid());

-- Spots: alle lesen, eingeloggte dürfen Spots anlegen (per google_place_id)
create policy spots_read on public.spots for select using (true);
create policy spots_insert on public.spots for insert to authenticated with check (created_by = auth.uid());

-- Besuche, Gemerkt
create policy visits_read on public.spot_visits for select using (true);
create policy visits_write on public.spot_visits for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy saves_own on public.spot_saves for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Listen: öffentliche oder eigene lesen, nur eigene ändern
create policy lists_read on public.lists for select using (is_public or owner_id = auth.uid());
create policy lists_write on public.lists for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy list_spots_read on public.list_spots for select using (
  exists (select 1 from public.lists l where l.id = list_id and (l.is_public or l.owner_id = auth.uid())));
create policy list_spots_write on public.list_spots for all using (
  exists (select 1 from public.lists l where l.id = list_id and l.owner_id = auth.uid()))
  with check (exists (select 1 from public.lists l where l.id = list_id and l.owner_id = auth.uid()));
create policy list_follows_read on public.list_follows for select using (true);
create policy list_follows_own on public.list_follows for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Gruppen
create policy groups_read on public.groups for select using (is_public or public.is_group_member(id));
create policy groups_insert on public.groups for insert to authenticated with check (owner_id = auth.uid());
create policy groups_update on public.groups for update using (public.is_group_host(id));
create policy groups_delete on public.groups for delete using (owner_id = auth.uid());
create policy members_read on public.group_members for select using (true);
create policy members_join on public.group_members for insert with check (
  user_id = auth.uid() and role = 'member'
  and exists (select 1 from public.groups g where g.id = group_id and g.is_public));
create policy members_leave on public.group_members for delete using (user_id = auth.uid() or public.is_group_host(group_id));

-- Events: öffentliche oder Gruppen-Events für Mitglieder
create policy events_read on public.events for select using (
  is_public or host_id = auth.uid() or (group_id is not null and public.is_group_member(group_id)));
create policy events_insert on public.events for insert to authenticated with check (
  host_id = auth.uid() and (group_id is null or public.is_group_member(group_id)));
create policy events_update on public.events for update using (host_id = auth.uid());
create policy events_delete on public.events for delete using (host_id = auth.uid());
create policy attendees_read on public.event_attendees for select using (true);
create policy attendees_own on public.event_attendees for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Momente: nur aktive (< 24h) und nicht von Blockierten sichtbar
create policy moments_read on public.moments for select using (
  (expires_at > now() and not public.is_blocked(author_id)) or author_id = auth.uid());
create policy moments_insert on public.moments for insert to authenticated with check (author_id = auth.uid());
create policy moments_delete on public.moments for delete using (author_id = auth.uid());

-- Moderation
create policy blocks_own on public.blocks for all using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());
create policy reports_insert on public.reports for insert to authenticated with check (reporter_id = auth.uid());

-- ───────────────────────── Storage für Momente ─────────────────────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('moments', 'moments', false, 52428800,
        array['image/jpeg', 'image/png', 'image/heic', 'video/mp4', 'video/quicktime'])
on conflict (id) do nothing;

-- Hochladen nur in den eigenen Ordner: moments/<user_id>/<datei>
create policy moments_upload on storage.objects for insert to authenticated with check (
  bucket_id = 'moments' and (storage.foldername(name))[1] = auth.uid()::text);
create policy moments_media_read on storage.objects for select to authenticated using (bucket_id = 'moments');
create policy moments_media_delete on storage.objects for delete using (
  bucket_id = 'moments' and (storage.foldername(name))[1] = auth.uid()::text);

-- Nachgeschärft nach Supabase-Sicherheitscheck (eingespielt als "harden_functions")
drop extension if exists pg_trgm;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.add_group_owner() from public, anon, authenticated;
