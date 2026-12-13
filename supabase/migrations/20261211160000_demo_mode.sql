-- Demo-Modus zum Testen (entfernbar)
alter table public.profiles add column if not exists is_demo boolean not null default false;
alter table public.moments add column if not exists media_credit text;
alter table public.spot_visits add column if not exists checked_in_at timestamptz;
-- Zuordnung Ortsname -> Spot für die Demo-Bots (nur Server, keine Policies)
create table if not exists public.demo_places (
  name text primary key,
  spot_id uuid not null references public.spots(id) on delete cascade
);
alter table public.demo_places enable row level security;
