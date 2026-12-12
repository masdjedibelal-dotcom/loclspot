-- Demo-Leben: Bots mit Persönlichkeit, Tagesplan und Aufenthaltsort (nur Server, keine Policies).
-- Komplett entfernbar: action "clear" (löscht Bots, Zeilen fallen per Cascade weg),
-- cron.unschedule('demo-life') und drop table der drei Tabellen.

create table if not exists public.demo_personas (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  home text not null,
  home_lat double precision not null,
  home_lng double precision not null,
  work text not null,
  work_lat double precision,
  work_lng double precision,
  job text,
  age int,
  rhythm text not null default 'normal',      -- frueh | normal | nachteule
  routine text,                               -- feste Gewohnheiten in Worten
  favorites text[] not null default '{}',     -- echte Lieblingsorte (Namen)
  interests text[] not null default '{}',
  created_at timestamptz not null default now()
);

-- Ein Tagesplan pro Bot und "Plan-Tag" (Tag beginnt um 5 Uhr Berliner Zeit).
create table if not exists public.demo_days (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  plan jsonb not null,
  flags jsonb not null default '{}'::jsonb,   -- erledigte Schritte (Moment gepostet, Gesuch erstellt ...)
  created_at timestamptz not null default now(),
  primary key (user_id, day)
);

-- Wo ist der Bot gerade (eingecheckter Spot oder null = zu Hause/Arbeit/unterwegs).
create table if not exists public.demo_state (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  spot_id uuid references public.spots(id) on delete set null,
  since timestamptz not null default now()
);

alter table public.demo_personas enable row level security;
alter table public.demo_days enable row level security;
alter table public.demo_state enable row level security;
