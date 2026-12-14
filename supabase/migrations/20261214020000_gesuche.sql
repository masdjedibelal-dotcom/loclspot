-- "Leute gesucht" in Gruppen (Belal 14.12.): ein Gesuch ist technisch eine
-- Aktivität ohne festen Termin (kind = 'gesuch'). Ersteller wählt, ob alle
-- direkt dabei sind (join_mode 'open') oder ob er Anfragen annimmt ('pick').
-- Wer dabei ist, landet im vorhandenen Aktivitäts-Chat. "Erledigt" setzt
-- expires_at = now(); danach ist der Chat zu.
alter table public.meetups add column if not exists kind text not null default 'activity';
alter table public.meetups add column if not exists join_mode text not null default 'open';
alter table public.meetups drop constraint if exists meetups_kind_check;
alter table public.meetups add constraint meetups_kind_check check (kind in ('activity', 'gesuch'));
alter table public.meetups drop constraint if exists meetups_join_mode_check;
alter table public.meetups add constraint meetups_join_mode_check check (join_mode in ('open', 'pick'));

alter table public.meetup_joins drop constraint if exists meetup_joins_status_check;
alter table public.meetup_joins add constraint meetup_joins_status_check
  check (status in ('going', 'interested', 'requested', 'declined'));

-- Ersteller darf eigene Aktivität/Gesuch ändern (Text, Plätze, erledigt).
drop policy if exists meetups_update on public.meetups;
create policy meetups_update on public.meetups for update to authenticated
  using (host_id = auth.uid()) with check (host_id = auth.uid());

-- Ersteller nimmt Anfragen an oder lehnt ab.
drop policy if exists meetup_joins_host_update on public.meetup_joins;
create policy meetup_joins_host_update on public.meetup_joins for update to authenticated
  using (exists (select 1 from public.meetups m where m.id = meetup_id and m.host_id = auth.uid()))
  with check (exists (select 1 from public.meetups m where m.id = meetup_id and m.host_id = auth.uid())
              and status in ('going', 'declined', 'requested'));

-- Bei "Ich wähle aus" wird aus einer Zusage eine Anfrage; nur der Ersteller
-- setzt 'going' oder 'declined'.
create or replace function public.meetup_join_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  mode text;
  host uuid;
begin
  select join_mode, host_id into mode, host from public.meetups where id = new.meetup_id;
  if auth.uid() is not null and auth.uid() = host then return new; end if;
  if tg_op = 'INSERT' then
    if new.status = 'declined' or (mode = 'pick' and new.status = 'going') then new.status := 'requested'; end if;
  elsif new.status is distinct from old.status then
    if new.status = 'declined' then raise exception 'not_allowed'; end if;
    if mode = 'pick' and new.status = 'going' then raise exception 'pick_mode'; end if;
    if old.status = 'declined' then raise exception 'declined'; end if;
  end if;
  return new;
end $$;
drop trigger if exists meetup_joins_guard on public.meetup_joins;
create trigger meetup_joins_guard before insert or update of status on public.meetup_joins
  for each row execute function public.meetup_join_guard();

-- Voll-Prüfung auch beim Annehmen (Update auf 'going').
create or replace function public.meetup_not_full()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  need int;
  have int;
begin
  if coalesce(new.status, 'going') <> 'going' then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'going' then return new; end if;
  select spots_needed into need from public.meetups where id = new.meetup_id;
  if need is null then return new; end if;
  select count(*) into have from public.meetup_joins
   where meetup_id = new.meetup_id and coalesce(status, 'going') = 'going' and user_id <> new.user_id;
  if have >= need then raise exception 'meetup_full'; end if;
  return new;
end $$;
drop trigger if exists meetup_joins_not_full on public.meetup_joins;
create trigger meetup_joins_not_full before insert or update of status on public.meetup_joins
  for each row execute function public.meetup_not_full();

-- Erledigte Gesuche: Chat geschlossen.
drop policy if exists meetup_messages_write on public.meetup_messages;
create policy meetup_messages_write on public.meetup_messages for insert to authenticated
  with check (user_id = auth.uid() and is_adult() and in_meetup(meetup_id)
    and not exists (select 1 from public.meetups m where m.id = meetup_id and m.kind = 'gesuch' and m.expires_at <= now()));
