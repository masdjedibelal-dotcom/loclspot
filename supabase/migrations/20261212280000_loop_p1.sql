-- Punkt 46 "Begeisterungs-Loop": Aktivitäts-Chat, "Ich bin da", Erinnerungen,
-- "Wie war's?", Wochenend-Push, Gruppen nur für Frauen.

-- ================================================================ Mini-Chat pro Aktivität
create table if not exists public.meetup_messages (
  id uuid primary key default gen_random_uuid(),
  meetup_id uuid not null references public.meetups(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists meetup_messages_meetup_idx on public.meetup_messages (meetup_id, created_at);
alter table public.meetup_messages enable row level security;

-- Dabei = Ersteller oder zugesagt (nicht nur interessiert).
create or replace function public.in_meetup(m uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.meetups where id = m and host_id = auth.uid())
      or exists (select 1 from public.meetup_joins where meetup_id = m and user_id = auth.uid() and status = 'going');
$$;
revoke execute on function public.in_meetup(uuid) from public, anon;
grant execute on function public.in_meetup(uuid) to authenticated, service_role;

drop policy if exists meetup_messages_read on public.meetup_messages;
create policy meetup_messages_read on public.meetup_messages for select to authenticated
  using (public.in_meetup(meetup_id) and not public.is_blocked(user_id));
drop policy if exists meetup_messages_write on public.meetup_messages;
create policy meetup_messages_write on public.meetup_messages for insert to authenticated
  with check (user_id = auth.uid() and public.is_adult() and public.in_meetup(meetup_id));
drop policy if exists meetup_messages_delete on public.meetup_messages;
create policy meetup_messages_delete on public.meetup_messages for delete to authenticated using (user_id = auth.uid());

drop trigger if exists limit_meetup_messages on public.meetup_messages;
create trigger limit_meetup_messages before insert on public.meetup_messages for each row execute function public.daily_limit('user_id', '500');
drop trigger if exists push_meetup_messages on public.meetup_messages;
create trigger push_meetup_messages after insert on public.meetup_messages for each row execute function public.push_enqueue();

do $$ begin
  alter publication supabase_realtime add table public.meetup_messages;
exception when others then null; end $$;

-- "Ich bin da" (eigene Zeile, Update-Regel gibt es schon).
alter table public.meetup_joins add column if not exists arrived_at timestamptz;

-- ================================================================ Zeitgesteuerte Pushes
-- Alle 10 Minuten: Erinnerung 2 h vorher, "Wie war's?" danach, Donnerstag 18 Uhr "Dein Wochenende".
-- Die Auswahl macht push-dispatch (type "cron"), doppelt wird über push_log verhindert.
create or replace function public.push_cron() returns void
language plpgsql security definer set search_path = public, vault, net as $$
declare sec text;
begin
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_hook_secret';
  perform net.http_post(
    url := 'https://udawplxnzxhichyrjtii.supabase.co/functions/v1/push-dispatch',
    body := jsonb_build_object('type', 'cron', 'record', '{}'::jsonb),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', sec),
    timeout_milliseconds := 20000
  );
end $$;
revoke execute on function public.push_cron() from public, anon, authenticated;

select cron.unschedule('loop-push') where exists (select 1 from cron.job where jobname = 'loop-push');
select cron.schedule('loop-push', '*/10 * * * *', 'select public.push_cron()');

-- ================================================================ Gruppen nur für Frauen
alter table public.groups add column if not exists women_only boolean not null default false;
alter table public.user_private add column if not exists gender text check (gender in ('female', 'male', 'diverse'));

-- Eigene Angabe ändern dürfen, Geburtsdatum bleibt fest.
create or replace function public.user_private_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then new.birthdate := old.birthdate; end if;
  return new;
end $$;
revoke execute on function public.user_private_guard() from public, anon, authenticated;
drop trigger if exists user_private_guard on public.user_private;
create trigger user_private_guard before update on public.user_private for each row execute function public.user_private_guard();
drop policy if exists user_private_update on public.user_private;
create policy user_private_update on public.user_private for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.is_woman() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_private where user_id = auth.uid() and gender = 'female');
$$;
revoke execute on function public.is_woman() from public, anon;
grant execute on function public.is_woman() to authenticated;

drop policy if exists members_join on public.group_members;
create policy members_join on public.group_members for insert to authenticated with check (
  user_id = auth.uid() and role = 'member'
  and exists (select 1 from public.groups g where g.id = group_members.group_id and g.is_public
              and (not g.women_only or public.is_woman()))
);
