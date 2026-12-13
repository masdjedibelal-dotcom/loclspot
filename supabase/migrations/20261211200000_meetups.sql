-- "Wer kommt mit?": spontane Treffen an einem Spot, 3 Stunden nach Start weg.
create table public.meetups (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.profiles(id) on delete cascade,
  spot_id uuid not null references public.spots(id) on delete cascade,
  starts_at timestamptz not null,
  note text check (char_length(note) <= 140),
  created_at timestamptz not null default now(),
  check (starts_at < created_at + interval '24 hours')
);
create index meetups_starts on public.meetups (starts_at);
create table public.meetup_joins (
  meetup_id uuid not null references public.meetups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (meetup_id, user_id)
);
alter table public.meetups enable row level security;
alter table public.meetup_joins enable row level security;
create policy meetups_read on public.meetups for select to authenticated
  using (starts_at > now() - interval '3 hours'
         and not exists (select 1 from public.blocks b where b.blocker_id = meetups.host_id and b.blocked_id = auth.uid()));
create policy meetups_insert on public.meetups for insert to authenticated with check (host_id = auth.uid());
create policy meetups_delete on public.meetups for delete to authenticated using (host_id = auth.uid());
create policy meetup_joins_read on public.meetup_joins for select to authenticated using (true);
create policy meetup_joins_insert on public.meetup_joins for insert to authenticated with check (user_id = auth.uid());
create policy meetup_joins_delete on public.meetup_joins for delete to authenticated using (user_id = auth.uid());
