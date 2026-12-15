-- Globales Kostenbudget für Google Places und Claude (Belal 14.12.).
-- Edge Functions messen jeden bezahlten Aufruf (_shared/budget.ts) und schreiben
-- die geschätzten Kosten in spend_log. spend_state() sagt pro Topf:
--   ok   = alles läuft
--   soft = ab soft_pct % vom Tages- oder Monatsdeckel: Extras aus (Titelbilder,
--          Spot-Fotos, neue Gegenden bei Google, Demo-Bots, Event-Abgleich)
--   hard = Deckel erreicht oder paused: keine bezahlten Aufrufe mehr, die App
--          bekommt leere Ergebnisse bzw. den Regel-Tagesplan, aber keine Fehler.
-- Beträge in Cent (Listenpreis, Freikontingent nicht abgezogen, also vorsichtig).

create table if not exists public.spend_budget (
  bucket text primary key,                -- 'google' | 'claude'
  day_cap_cents integer not null,
  month_cap_cents integer not null,
  soft_pct integer not null default 70 check (soft_pct between 1 and 100),
  paused boolean not null default false,  -- Notschalter: sofort 'hard'
  updated_at timestamptz not null default now()
);

create table if not exists public.spend_log (
  bucket text not null,
  day date not null,
  sku text not null,
  calls integer not null default 0,
  cents numeric(12, 3) not null default 0,
  primary key (bucket, day, sku)
);

alter table public.spend_budget enable row level security;
alter table public.spend_log enable row level security;
-- Keine Policies: nur die Service-Rolle (Edge Functions, später Admin-Dashboard) liest und schreibt.

insert into public.spend_budget (bucket, day_cap_cents, month_cap_cents, soft_pct) values
  ('google', 1500, 25000, 70),
  ('claude', 300, 3000, 70)
on conflict (bucket) do nothing;

-- Kosten verbuchen (Tag in Berliner Zeit).
create or replace function public.spend_add(p_bucket text, p_sku text, p_calls integer, p_cents numeric)
returns void language sql security definer set search_path = public as $$
  insert into public.spend_log (bucket, day, sku, calls, cents)
  values (p_bucket, (now() at time zone 'Europe/Berlin')::date, p_sku, p_calls, p_cents)
  on conflict (bucket, day, sku) do update
    set calls = spend_log.calls + excluded.calls, cents = spend_log.cents + excluded.cents;
$$;

-- Zustand aller Töpfe, z. B. {"google": "ok", "claude": "soft"}.
create or replace function public.spend_state()
returns jsonb language sql stable security definer set search_path = public as $$
  with today as (select (now() at time zone 'Europe/Berlin')::date d),
  sums as (
    select b.bucket, b.day_cap_cents, b.month_cap_cents, b.soft_pct, b.paused,
      coalesce(sum(l.cents) filter (where l.day = t.d), 0) as day_cents,
      coalesce(sum(l.cents) filter (where l.day >= date_trunc('month', t.d)::date), 0) as month_cents
    from public.spend_budget b cross join today t
    left join public.spend_log l on l.bucket = b.bucket and l.day >= date_trunc('month', t.d)::date
    group by b.bucket, b.day_cap_cents, b.month_cap_cents, b.soft_pct, b.paused
  )
  select coalesce(jsonb_object_agg(bucket, case
    when paused or day_cents >= day_cap_cents or month_cents >= month_cap_cents then 'hard'
    when day_cents >= day_cap_cents * soft_pct / 100.0 or month_cents >= month_cap_cents * soft_pct / 100.0 then 'soft'
    else 'ok' end), '{}'::jsonb)
  from sums;
$$;

revoke all on function public.spend_add(text, text, integer, numeric) from public, anon, authenticated;
revoke all on function public.spend_state() from public, anon, authenticated;
grant execute on function public.spend_add(text, text, integer, numeric) to service_role;
grant execute on function public.spend_state() to service_role;

-- Übersicht fürs spätere Dashboard: Kosten pro Tag und Topf.
create or replace view public.spend_daily with (security_invoker = true) as
  select bucket, day, sum(calls) as calls, round(sum(cents) / 100, 2) as euro
  from public.spend_log group by bucket, day order by day desc, bucket;
revoke all on public.spend_daily from anon, authenticated;

-- Demo-Bots und Event-Abgleich laufen nur, solange alle Töpfe "ok" sind.
-- (Live per cron.alter_job: die demo-Crons haben am Ende "where public.spend_all_ok()".)
create or replace function public.spend_all_ok() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select bool_and(v = 'ok') from jsonb_each_text(public.spend_state()) as t(k, v)), true);
$$;
revoke all on function public.spend_all_ok() from public, anon, authenticated;
select cron.alter_job(jobid, command := regexp_replace(command, ';\s*$', E'\n  where public.spend_all_ok();\n'))
from cron.job where jobname in ('demo-tick', 'demo-dm', 'demo-life') and command not like '%spend_all_ok%';

create or replace function public.events_sync_cron()
 returns void language plpgsql security definer set search_path to 'public', 'vault', 'net'
as $function$
declare sec text;
begin
  -- Globales Kostenbudget: ab "soft" keinen Event-Abgleich (sucht Orte bei Google).
  if not public.spend_all_ok() then return; end if;
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_hook_secret';
  perform net.http_post(
    url := 'https://udawplxnzxhichyrjtii.supabase.co/functions/v1/events-sync',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', sec),
    timeout_milliseconds := 60000
  );
end $function$;
