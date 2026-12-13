-- Belal 12.12.: keine Live-Momente von Demo-Bots. Nichts löschen, nur ablaufen lassen.
-- Rückgängig: drop trigger zz_demo_moment_off on public.moments;
create or replace function public.demo_moment_off() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from profiles p where p.id = new.author_id and p.is_demo) then
    new.expires_at := now();
  end if;
  return new;
end $$;
drop trigger if exists zz_demo_moment_off on public.moments;
create trigger zz_demo_moment_off before insert or update of expires_at on public.moments
  for each row execute function public.demo_moment_off();
update public.moments m set expires_at = now()
  from public.profiles p where p.id = m.author_id and p.is_demo and m.expires_at > now();
