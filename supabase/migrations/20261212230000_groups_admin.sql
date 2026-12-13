-- Gruppen-Verwaltung: Thema, Admins ernennen, Gründer geschützt.

-- 1) Thema (Kategorie) einer Gruppe, wie die Filter in der App.
alter table public.groups add column if not exists category text
  check (category is null or char_length(category) <= 30);
alter table public.groups drop constraint if exists groups_name_len;
alter table public.groups add constraint groups_name_len check (char_length(name) <= 60) not valid;
alter table public.groups drop constraint if exists groups_about_len;
alter table public.groups add constraint groups_about_len check (about is null or char_length(about) <= 280) not valid;

-- 2) Admins dürfen Rollen ändern (nur member/host).
drop policy if exists members_set_role on public.group_members;
create policy members_set_role on public.group_members for update
  using (public.is_group_host(group_id))
  with check (public.is_group_host(group_id) and role in ('member', 'host'));

-- 3) Schutz: Gründer kann nicht entfernt oder herabgestuft werden,
--    owner_id einer Gruppe ist unveränderlich, bei Rollenwechsel ändert sich nur die Rolle.
create or replace function public.group_members_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  select owner_id into v_owner from groups where id = coalesce(old.group_id, new.group_id);
  if tg_op = 'DELETE' then
    if v_owner is not null and old.user_id = v_owner then
      raise exception 'Gründer kann nicht entfernt werden';
    end if;
    return old;
  end if;
  if new.group_id <> old.group_id or new.user_id <> old.user_id then
    raise exception 'Nur die Rolle ist änderbar';
  end if;
  if old.user_id = v_owner and new.role <> 'host' then
    raise exception 'Gründer bleibt Admin';
  end if;
  return new;
end $$;
revoke execute on function public.group_members_guard() from public, anon, authenticated;
drop trigger if exists group_members_guard on public.group_members;
create trigger group_members_guard before update or delete on public.group_members
  for each row execute function public.group_members_guard();

create or replace function public.groups_owner_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.owner_id <> old.owner_id then
    raise exception 'Gründer ist unveränderlich';
  end if;
  return new;
end $$;
revoke execute on function public.groups_owner_guard() from public, anon, authenticated;
drop trigger if exists groups_owner_guard on public.groups;
create trigger groups_owner_guard before update on public.groups
  for each row execute function public.groups_owner_guard();
