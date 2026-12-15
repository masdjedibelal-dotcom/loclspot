-- Admin-Dashboard: Protokoll aller Admin-Aktionen und manuelles Ausblenden von Inhalten.
-- Beide Tabellen nur für die Service-Rolle (Edge Function "admin" prüft app_admins).
-- Rückgängig: drop table public.admin_log, public.admin_hidden; is_hidden aus security_p1 wiederherstellen.

create table if not exists public.admin_log (
  id bigint generated always as identity primary key,
  admin_id uuid references auth.users(id) on delete set null,
  action text not null,
  target_type text,
  target_id text,
  detail jsonb,
  created_at timestamptz not null default now()
);
create index if not exists admin_log_created_idx on public.admin_log (created_at desc);
alter table public.admin_log enable row level security;
revoke all on public.admin_log from anon, authenticated;

create table if not exists public.admin_hidden (
  target_type text not null,
  target_id uuid not null,
  hidden_by uuid references auth.users(id) on delete set null,
  reason text,
  created_at timestamptz not null default now(),
  primary key (target_type, target_id)
);
alter table public.admin_hidden enable row level security;
revoke all on public.admin_hidden from anon, authenticated;

-- Ausgeblendet ist ein Inhalt, wenn ein Admin ihn ausgeblendet hat
-- oder (wie bisher) mind. 3 Melder mit Konto älter als 7 Tage offen gemeldet haben.
create or replace function public.is_hidden(kind text, target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admin_hidden h where h.target_type = kind and h.target_id = target)
      or (select count(distinct r.reporter_id) >= 3 from public.reports r
          join public.profiles p on p.id = r.reporter_id and p.created_at < now() - interval '7 days'
          where r.target_type = kind and r.target_id = target and r.status = 'open');
$$;
