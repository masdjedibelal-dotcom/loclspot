-- Kennzahlen "gespeichert" und "empfohlen" (Belal 16.12.: "Leute können doch
-- speichern und senden, das kann man als Kennzahlen Saves und empfohlen").
--
-- gespeichert: wie viele Personen einen Ort gespeichert / als Lieblingsspot
--   markiert haben, bzw. ein Event zugesagt oder sich gemerkt haben.
-- empfohlen: wie viele Personen den Ort / das Event an jemanden geschickt
--   haben (Chat mit Ort- oder Event-Karte, oder über das Teilen-Blatt).
-- Jede Person zählt je Ort/Event höchstens einmal, dale-Team-Profile nicht.
-- Die App zeigt eine Zahl erst ab 10 und nutzt beide fürs Scoring.

-- 1) Teilen über das Teilen-Blatt (WhatsApp & Co.) merkt sich die App hier.
create table if not exists public.share_log (
  id bigserial primary key,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('spot', 'event')),
  ref uuid not null,
  created_at timestamptz not null default now()
);
create index if not exists share_log_ref_idx on public.share_log (kind, ref);
create index if not exists share_log_user_idx on public.share_log (user_id, created_at desc);
alter table public.share_log enable row level security;
drop policy if exists share_log_insert_own on public.share_log;
create policy share_log_insert_own on public.share_log for insert to authenticated with check (user_id = auth.uid());

-- Höchstens 100 Einträge pro Person und Tag (Schutz vor Hochzählen).
create or replace function public.share_log_limit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from share_log where user_id = new.user_id and created_at > now() - interval '1 day') >= 100 then
    return null;
  end if;
  return new;
end $$;
revoke execute on function public.share_log_limit() from public, anon, authenticated;
drop trigger if exists share_log_limit on public.share_log;
create trigger share_log_limit before insert on public.share_log for each row execute function public.share_log_limit();

-- 2) Die Zahlen (öffentlich lesbar, nur Summen, keine Personen).
create table if not exists public.item_stats (
  kind text not null check (kind in ('spot', 'event')),
  ref uuid not null,
  saves int not null default 0,
  recs int not null default 0,
  updated_at timestamptz not null default now(),
  primary key (kind, ref)
);
alter table public.item_stats enable row level security;
drop policy if exists item_stats_read on public.item_stats;
create policy item_stats_read on public.item_stats for select to anon, authenticated using (true);

create or replace function public.item_stats_refresh() returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  create temp table if not exists _stats (kind text, ref uuid, saves int, recs int) on commit drop;
  truncate _stats;
  insert into _stats
  with real_users as (select id from profiles where not is_demo),
  spot_saved as (
    select spot_id ref, count(distinct user_id) n from (
      select user_id, spot_id from spot_saves
      union select user_id, spot_id from fav_spots
    ) x where user_id in (select id from real_users) group by spot_id
  ),
  spot_sent as (
    select ref, count(distinct user_id) n from (
      select sender_id user_id, substring(body from '⟦spot:([0-9a-f-]{36})')::uuid ref from direct_messages where body like '%⟦spot:%'
      union select user_id, substring(body from '⟦spot:([0-9a-f-]{36})')::uuid from meetup_messages where body like '%⟦spot:%'
      union select user_id, ref from share_log where kind = 'spot'
    ) x where ref is not null and user_id in (select id from real_users) group by ref
  ),
  event_saved as (
    select event_id ref, count(distinct user_id) n from event_attendees
     where status in ('going', 'interested') and user_id in (select id from real_users) group by event_id
  ),
  event_sent as (
    select ref, count(distinct user_id) n from (
      select sender_id user_id, substring(body from '⟦item:event\|([0-9a-f-]{36})')::uuid ref from direct_messages where body like '%⟦item:event|%'
      union select user_id, substring(body from '⟦item:event\|([0-9a-f-]{36})')::uuid from meetup_messages where body like '%⟦item:event|%'
      union select user_id, ref from share_log where kind = 'event'
    ) x where ref is not null and user_id in (select id from real_users) group by ref
  )
  select 'spot', coalesce(a.ref, b.ref), coalesce(a.n, 0), coalesce(b.n, 0)
    from spot_saved a full join spot_sent b on b.ref = a.ref
  union all
  select 'event', coalesce(a.ref, b.ref), coalesce(a.n, 0), coalesce(b.n, 0)
    from event_saved a full join event_sent b on b.ref = a.ref;

  insert into item_stats (kind, ref, saves, recs, updated_at)
  select kind, ref, saves, recs, now() from _stats
  on conflict (kind, ref) do update set saves = excluded.saves, recs = excluded.recs, updated_at = now()
    where item_stats.saves <> excluded.saves or item_stats.recs <> excluded.recs;
  delete from item_stats s where not exists (select 1 from _stats t where t.kind = s.kind and t.ref = s.ref);
end $$;
revoke execute on function public.item_stats_refresh() from public, anon, authenticated;

-- Alle 30 Minuten neu zählen.
do $$ begin
  perform cron.unschedule('item-stats') where exists (select 1 from cron.job where jobname = 'item-stats');
exception when others then null;
end $$;
select cron.schedule('item-stats', '*/30 * * * *', 'select public.item_stats_refresh()');
select public.item_stats_refresh();
