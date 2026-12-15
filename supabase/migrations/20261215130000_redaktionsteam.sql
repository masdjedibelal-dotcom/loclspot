-- dale-Redaktionsteam (Belal 15.12.): 20 gekennzeichnete Team-Profile statt 50 Demo-Bots.
-- Team-Profile behalten profiles.is_demo = true (Statistik zählt sie nicht als Nutzer).
-- Sie halten sich an guten Orten auf (Check-in) und sind fest in Gruppen. Sie posten nichts.
-- Steuerung im Admin-Dashboard (Seite "Redaktion"), Cron über Edge Function "team".

create table if not exists public.team_members (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  key text not null unique,            -- z. B. 'lena' (Nutzername dale.lena)
  active boolean not null default true,
  spot_id uuid references public.spots(id) on delete set null, -- wo die Person gerade eingecheckt ist
  since timestamptz,                                           -- seit wann dort
  created_at timestamptz not null default now()
);
alter table public.team_members enable row level security; -- nur Service-Rolle

create table if not exists public.team_settings (
  id smallint primary key default 1 check (id = 1),
  paused boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into public.team_settings (id) values (1) on conflict do nothing;
alter table public.team_settings enable row level security; -- nur Service-Rolle

-- Echte Nutzer dürfen sich nicht "… von dale" nennen (Nutzernamen dale.* sind schon reserviert).
create or replace function public.profiles_flags_guard()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare n text;
begin
  if auth.uid() is null then return new; end if;
  if tg_op = 'UPDATE' then
    new.is_creator := old.is_creator;
    new.is_demo := old.is_demo;
  else
    new.is_creator := false;
    new.is_demo := false;
  end if;
  if tg_op = 'UPDATE' and new.display_name is not distinct from old.display_name then return new; end if;
  n := lower(regexp_replace(coalesce(new.display_name, ''), '[^[:alnum:]]', '', 'g'));
  if n in ('dale', 'daleapp', 'admin', 'administrator', 'support', 'offiziell', 'official', 'moderator', 'mod', 'team', 'system')
     or n ~ '^dale(team|support|offiziell|official|admin|app|redaktion)' or n ~ '(team|support|admin|redaktion)dale$'
     or n ~ 'vondale$' then
    raise exception 'name_reserved';
  end if;
  return new;
end $function$;
