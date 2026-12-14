-- Belal 14.12.: Zahl am App-Icon und im Postfach = nur, wo man handeln muss.
-- Ungelesene Chats (Direkt, Aktivität, Gesuch) + offene Anfragen zu eigenen Gesuchen.

-- Wann habe ich einen Aktivitäts-/Gesuch-Chat zuletzt gelesen?
create table if not exists public.meetup_reads (
  user_id uuid not null references auth.users(id) on delete cascade,
  meetup_id uuid not null references public.meetups(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (user_id, meetup_id)
);
alter table public.meetup_reads enable row level security;
drop policy if exists meetup_reads_own on public.meetup_reads;
create policy meetup_reads_own on public.meetup_reads for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Zählfunktion (für push-dispatch mit Service-Rolle).
create or replace function public.badge_count(p_user uuid)
returns table (chats int, requests int)
language sql stable security definer set search_path = public as $$
  select
    (
      (select count(distinct d.sender_id) from direct_messages d
         left join chat_prefs cp on cp.user_id = p_user and cp.partner_id = d.sender_id
        where d.recipient_id = p_user and d.read_at is null
          and d.created_at > now() - interval '30 days'
          and (cp.hidden_before is null or d.created_at > cp.hidden_before)
          and not exists (select 1 from blocks b where b.blocker_id = p_user and b.blocked_id = d.sender_id))
      +
      (select count(*) from meetups m
        where (m.expires_at is null or m.expires_at > now() - interval '1 day')
          and (m.host_id = p_user or exists (select 1 from meetup_joins j where j.meetup_id = m.id and j.user_id = p_user and j.status = 'going'))
          and exists (
            select 1 from meetup_messages mm
             where mm.meetup_id = m.id and mm.user_id <> p_user
               and mm.created_at > coalesce(
                 (select r.read_at from meetup_reads r where r.user_id = p_user and r.meetup_id = m.id),
                 (select j.created_at from meetup_joins j where j.meetup_id = m.id and j.user_id = p_user),
                 m.created_at)))
    )::int,
    (select count(*) from meetup_joins j join meetups m on m.id = j.meetup_id
      where m.host_id = p_user and j.status = 'requested'
        and (m.expires_at is null or m.expires_at > now()))::int
$$;
revoke execute on function public.badge_count(uuid) from public, anon, authenticated;

-- Für die App: nur die eigene Zahl.
create or replace function public.my_badge()
returns table (chats int, requests int)
language sql stable security definer set search_path = public as $$
  select * from public.badge_count(auth.uid()) where auth.uid() is not null
$$;
revoke execute on function public.my_badge() from public, anon;
grant execute on function public.my_badge() to authenticated;

-- Push bei Gesuch-Anfrage (an Ersteller) und bei Annahme (an Angefragte).
-- Eigene Trigger-Funktion, weil push-dispatch den alten Status braucht.
create or replace function public.push_enqueue_join() returns trigger
language plpgsql security definer set search_path = public, vault, net as $$
declare sec text;
begin
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_hook_secret';
  perform net.http_post(
    url := 'https://udawplxnzxhichyrjtii.supabase.co/functions/v1/push-dispatch',
    body := jsonb_build_object('type', 'meetup_joins', 'record',
      to_jsonb(new) || jsonb_build_object('old_status', case when tg_op = 'UPDATE' then old.status end)),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', sec),
    timeout_milliseconds := 5000
  );
  return new;
exception when others then
  return new;
end $$;
revoke execute on function public.push_enqueue_join() from public, anon, authenticated;

drop trigger if exists push_meetup_joins on public.meetup_joins;
create trigger push_meetup_joins after insert or update of status on public.meetup_joins
  for each row when (new.status in ('going', 'requested')) execute function public.push_enqueue_join();
