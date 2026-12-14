-- Freunde einladen (Belal 14.12.): Eingeladene werden nach einem Tipp
-- direkt Freunde (gegenseitiges Folgen). Der Code im Einladungslink belegt,
-- dass die Einladung echt ist.
create table if not exists public.invite_codes (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  code text not null unique,
  created_at timestamptz not null default now()
);
alter table public.invite_codes enable row level security;
-- Kein direkter Zugriff; nur über die Funktionen unten.

create or replace function public.my_invite_code()
returns text language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  select code into c from invite_codes where user_id = auth.uid();
  if c is null then
    c := lower(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
    insert into invite_codes(user_id, code) values (auth.uid(), c)
      on conflict (user_id) do update set code = invite_codes.code returning code into c;
  end if;
  return c;
end $$;

-- Wer hat eingeladen? Nur Name und Bild, damit die App fragen kann.
create or replace function public.invite_info(p_code text)
returns table(id uuid, username text, display_name text, avatar_url text)
language sql stable security definer set search_path = public as $$
  select p.id, p.username, p.display_name, p.avatar_url
  from invite_codes i join profiles p on p.id = i.user_id
  where i.code = lower(p_code) and auth.uid() is not null and p.id <> auth.uid() and not is_blocked(p.id);
$$;

-- Einladung annehmen: beide folgen sich. Nur für neue Konten (7 Tage).
create or replace function public.accept_invite(p_code text)
returns uuid language plpgsql security definer set search_path = public as $$
declare inviter uuid; me uuid := auth.uid();
begin
  if me is null then raise exception 'not_signed_in'; end if;
  select user_id into inviter from invite_codes where code = lower(p_code);
  if inviter is null or inviter = me then raise exception 'invalid_invite'; end if;
  if is_blocked(inviter) then raise exception 'invalid_invite'; end if;
  if not exists (select 1 from profiles where id = me and created_at > now() - interval '7 days') then
    raise exception 'invite_too_old';
  end if;
  insert into follows(follower_id, followee_id) values (me, inviter), (inviter, me) on conflict do nothing;
  return inviter;
end $$;

revoke all on function public.my_invite_code() from public, anon;
revoke all on function public.invite_info(text) from public, anon;
revoke all on function public.accept_invite(text) from public, anon;
grant execute on function public.my_invite_code() to authenticated;
grant execute on function public.invite_info(text) to authenticated;
grant execute on function public.accept_invite(text) to authenticated;
