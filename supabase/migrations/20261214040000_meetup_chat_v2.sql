-- Aktivitäts-Chat wie Direkt- und Gruppen-Chat (Belal 14.12.):
-- Fotos, Antworten, Bearbeiten (15 Min.) und Reaktionen.

alter table public.meetup_messages add column if not exists image_path text;
alter table public.meetup_messages add column if not exists edited_at timestamptz;
alter table public.meetup_messages add column if not exists reply_to uuid references public.meetup_messages(id) on delete set null;

-- Eigene Nachricht bearbeiten: nur der Text, 15 Minuten lang.
drop policy if exists meetup_messages_edit on public.meetup_messages;
create policy meetup_messages_edit on public.meetup_messages for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.mm_guard_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if new.body is distinct from old.body then
    if old.created_at < now() - interval '15 minutes' then
      raise exception 'Nachrichten lassen sich nur 15 Minuten lang bearbeiten';
    end if;
    new.edited_at := now();
  end if;
  new.user_id := old.user_id; new.meetup_id := old.meetup_id;
  new.created_at := old.created_at; new.reply_to := old.reply_to;
  new.image_path := old.image_path;
  return new;
end $$;
drop trigger if exists mm_guard_update on public.meetup_messages;
create trigger mm_guard_update before update on public.meetup_messages
  for each row execute function public.mm_guard_update();

-- Reaktionen auch im Aktivitäts-Chat.
alter table public.message_reactions drop constraint if exists message_reactions_kind_check;
alter table public.message_reactions add constraint message_reactions_kind_check check (kind in ('group', 'dm', 'meetup'));
create policy "reaktionen lesen aktivitaet" on public.message_reactions for select to authenticated using (
  kind = 'meetup' and exists (select 1 from public.meetup_messages m where m.id = message_id and public.in_meetup(m.meetup_id)));
create policy "reagieren aktivitaet" on public.message_reactions for insert to authenticated with check (
  user_id = auth.uid() and kind = 'meetup'
  and exists (select 1 from public.meetup_messages m where m.id = message_id and public.in_meetup(m.meetup_id)));
