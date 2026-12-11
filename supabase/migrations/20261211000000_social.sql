-- locl Redesign: Freunde, Besuche/Empfehlungen, Communities und Treffen.
-- NOCH NICHT EINGESPIELT. Vor dem Einspielen gegen das echte Schema prüfen
-- (Typ von places.id und profiles.id). Alles idempotent (IF NOT EXISTS).

-- Freundschaften (gerichtet angefragt, beidseitig nach Annahme)
create table if not exists public.friendships (
  requester_id uuid not null references auth.users(id) on delete cascade,
  addressee_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  primary key (requester_id, addressee_id),
  check (requester_id <> addressee_id)
);

create or replace function public.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.friendships
    where status = 'accepted'
      and ((requester_id = a and addressee_id = b) or (requester_id = b and addressee_id = a))
  );
$$;

-- „war hier“ und Empfehlungen zu einem Spot
create table if not exists public.spot_visits (
  user_id uuid not null references auth.users(id) on delete cascade,
  place_id uuid not null,
  visits int not null default 1 check (visits > 0),
  quote text check (char_length(quote) <= 280),
  recommended boolean not null default false,
  last_visit_at timestamptz not null default now(),
  primary key (user_id, place_id)
);
create index if not exists spot_visits_place_idx on public.spot_visits(place_id);

-- Communities (Gruppen), optional an eine Liste gekoppelt
create table if not exists public.communities (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60),
  about text,
  color text not null default 'sun',
  collab_id uuid,
  city text not null default 'München',
  created_at timestamptz not null default now()
);

create table if not exists public.community_members (
  community_id uuid not null references public.communities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('member', 'host')),
  joined_at timestamptz not null default now(),
  primary key (community_id, user_id)
);

create table if not exists public.meetups (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities(id) on delete cascade,
  title text not null,
  place_id uuid,
  starts_at timestamptz not null,
  note text,
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists meetups_community_idx on public.meetups(community_id, starts_at);

create table if not exists public.meetup_attendees (
  meetup_id uuid not null references public.meetups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (meetup_id, user_id)
);

create table if not exists public.meetup_messages (
  id uuid primary key default gen_random_uuid(),
  meetup_id uuid not null references public.meetups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists meetup_messages_meetup_idx on public.meetup_messages(meetup_id, created_at);

-- Row Level Security
alter table public.friendships enable row level security;
alter table public.spot_visits enable row level security;
alter table public.communities enable row level security;
alter table public.community_members enable row level security;
alter table public.meetups enable row level security;
alter table public.meetup_attendees enable row level security;
alter table public.meetup_messages enable row level security;

create or replace function public.is_member(c uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.community_members where community_id = c and user_id = auth.uid());
$$;

drop policy if exists "friendships: eigene sehen" on public.friendships;
create policy "friendships: eigene sehen" on public.friendships for select
  using (auth.uid() in (requester_id, addressee_id));
drop policy if exists "friendships: anfragen" on public.friendships;
create policy "friendships: anfragen" on public.friendships for insert
  with check (auth.uid() = requester_id and status = 'pending');
drop policy if exists "friendships: annehmen" on public.friendships;
create policy "friendships: annehmen" on public.friendships for update
  using (auth.uid() = addressee_id) with check (auth.uid() = addressee_id);
drop policy if exists "friendships: lösen" on public.friendships;
create policy "friendships: lösen" on public.friendships for delete
  using (auth.uid() in (requester_id, addressee_id));

drop policy if exists "visits: eigene und von Freunden" on public.spot_visits;
create policy "visits: eigene und von Freunden" on public.spot_visits for select
  using (auth.uid() = user_id or public.are_friends(auth.uid(), user_id));
drop policy if exists "visits: eigene schreiben" on public.spot_visits;
create policy "visits: eigene schreiben" on public.spot_visits for all
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "communities: alle sehen" on public.communities;
create policy "communities: alle sehen" on public.communities for select using (true);
drop policy if exists "communities: anlegen" on public.communities;
create policy "communities: anlegen" on public.communities for insert with check (auth.uid() = owner_id);
drop policy if exists "communities: owner ändert" on public.communities;
create policy "communities: owner ändert" on public.communities for update using (auth.uid() = owner_id);
drop policy if exists "communities: owner löscht" on public.communities;
create policy "communities: owner löscht" on public.communities for delete using (auth.uid() = owner_id);

drop policy if exists "members: alle sehen" on public.community_members;
create policy "members: alle sehen" on public.community_members for select using (true);
drop policy if exists "members: selbst beitreten" on public.community_members;
create policy "members: selbst beitreten" on public.community_members for insert
  with check (auth.uid() = user_id and role = 'member');
drop policy if exists "members: selbst austreten" on public.community_members;
create policy "members: selbst austreten" on public.community_members for delete using (auth.uid() = user_id);

drop policy if exists "meetups: alle sehen" on public.meetups;
create policy "meetups: alle sehen" on public.meetups for select using (true);
drop policy if exists "meetups: Mitglieder planen" on public.meetups;
create policy "meetups: Mitglieder planen" on public.meetups for insert
  with check (auth.uid() = created_by and public.is_member(community_id));
drop policy if exists "meetups: Ersteller ändert" on public.meetups;
create policy "meetups: Ersteller ändert" on public.meetups for update using (auth.uid() = created_by);
drop policy if exists "meetups: Ersteller löscht" on public.meetups;
create policy "meetups: Ersteller löscht" on public.meetups for delete using (auth.uid() = created_by);

drop policy if exists "attendees: alle sehen" on public.meetup_attendees;
create policy "attendees: alle sehen" on public.meetup_attendees for select using (true);
drop policy if exists "attendees: selbst zusagen" on public.meetup_attendees;
create policy "attendees: selbst zusagen" on public.meetup_attendees for insert with check (auth.uid() = user_id);
drop policy if exists "attendees: selbst absagen" on public.meetup_attendees;
create policy "attendees: selbst absagen" on public.meetup_attendees for delete using (auth.uid() = user_id);

drop policy if exists "messages: Mitglieder lesen" on public.meetup_messages;
create policy "messages: Mitglieder lesen" on public.meetup_messages for select
  using (exists (select 1 from public.meetups m where m.id = meetup_id and public.is_member(m.community_id)));
drop policy if exists "messages: Mitglieder schreiben" on public.meetup_messages;
create policy "messages: Mitglieder schreiben" on public.meetup_messages for insert
  with check (auth.uid() = user_id and exists (select 1 from public.meetups m where m.id = meetup_id and public.is_member(m.community_id)));
drop policy if exists "messages: eigene löschen" on public.meetup_messages;
create policy "messages: eigene löschen" on public.meetup_messages for delete using (auth.uid() = user_id);
