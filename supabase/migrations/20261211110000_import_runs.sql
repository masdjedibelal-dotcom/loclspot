-- Protokoll für den Google-Places-Import (eingespielt als "import_runs")
create table public.import_runs (
  id bigint generated always as identity primary key,
  source text not null,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  inserted int,
  requests int,
  error text
);
alter table public.import_runs enable row level security;
create extension if not exists pg_net with schema extensions;
