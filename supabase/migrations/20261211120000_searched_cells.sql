-- Raster-Cache für die Live-Suche (eingespielt als "searched_cells")
create table public.searched_cells (
  cell text primary key,
  searched_at timestamptz not null default now()
);
alter table public.searched_cells enable row level security;
alter table public.spots alter column city set default '';
