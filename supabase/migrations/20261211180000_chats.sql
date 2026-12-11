-- Chats: Gruppen-Chat und Direktnachrichten
create or replace function public.is_group_member(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from group_members where group_id = g and user_id = auth.uid())
$$;

create table public.group_messages (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index on public.group_messages (group_id, created_at desc);
alter table public.group_messages enable row level security;
create policy "gruppe lesen" on public.group_messages for select to authenticated using (public.is_group_member(group_id));
create policy "gruppe schreiben" on public.group_messages for insert to authenticated
  with check (user_id = auth.uid() and public.is_group_member(group_id));
create policy "eigene loeschen" on public.group_messages for delete to authenticated using (user_id = auth.uid());

create table public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  check (sender_id <> recipient_id)
);
create index on public.direct_messages (recipient_id, created_at desc);
create index on public.direct_messages (sender_id, created_at desc);
alter table public.direct_messages enable row level security;
create policy "eigene dms lesen" on public.direct_messages for select to authenticated
  using (auth.uid() in (sender_id, recipient_id));
create policy "dm senden" on public.direct_messages for insert to authenticated
  with check (sender_id = auth.uid() and not exists (
    select 1 from public.blocks b where b.blocker_id = recipient_id and b.blocked_id = auth.uid()));
create policy "dm gelesen markieren" on public.direct_messages for update to authenticated
  using (recipient_id = auth.uid()) with check (recipient_id = auth.uid());
create policy "eigene dm loeschen" on public.direct_messages for delete to authenticated using (sender_id = auth.uid());

alter publication supabase_realtime add table public.group_messages, public.direct_messages;
