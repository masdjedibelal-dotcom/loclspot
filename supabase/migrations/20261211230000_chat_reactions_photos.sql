-- Chat: Reaktionen (wie WhatsApp) und Fotos in Gruppen- und Direktnachrichten
create table public.message_reactions (
  message_id uuid not null,
  kind text not null check (kind in ('group', 'dm')),
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 8),
  created_at timestamptz not null default now(),
  primary key (message_id, kind, user_id)
);
alter table public.message_reactions enable row level security;
create policy "reaktionen lesen" on public.message_reactions for select to authenticated using (
  (kind = 'group' and exists (select 1 from public.group_messages m where m.id = message_id and public.is_group_member(m.group_id)))
  or (kind = 'dm' and exists (select 1 from public.direct_messages d where d.id = message_id and auth.uid() in (d.sender_id, d.recipient_id))));
create policy "reagieren" on public.message_reactions for insert to authenticated with check (
  user_id = auth.uid() and (
  (kind = 'group' and exists (select 1 from public.group_messages m where m.id = message_id and public.is_group_member(m.group_id)))
  or (kind = 'dm' and exists (select 1 from public.direct_messages d where d.id = message_id and auth.uid() in (d.sender_id, d.recipient_id)))));
create policy "reaktion aendern" on public.message_reactions for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "reaktion loeschen" on public.message_reactions for delete to authenticated using (user_id = auth.uid());
alter publication supabase_realtime add table public.message_reactions;

-- Fotos: Pfad im privaten Bucket "chat"; App lädt per signierter URL (1 Std.)
alter table public.group_messages add column image_path text;
alter table public.direct_messages add column image_path text;
insert into storage.buckets (id, name, public) values ('chat', 'chat', false) on conflict do nothing;
create policy "chat hochladen" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "chat lesen" on storage.objects for select to authenticated using (bucket_id = 'chat');
