-- Momente: Server prüft "echt vor Ort" (max. 200 m vom Spot) und erzwingt 24 Stunden Laufzeit.
create or replace function public.check_moment_on_site() returns trigger
language plpgsql set search_path = public as $$
declare s record; d double precision;
begin
  select lat, lng into s from public.spots where id = new.spot_id;
  if s.lat is null then raise exception 'Spot ohne Standort'; end if;
  d := 6371000 * 2 * asin(sqrt(
        power(sin(radians(new.posted_lat - s.lat) / 2), 2) +
        cos(radians(s.lat)) * cos(radians(new.posted_lat)) *
        power(sin(radians(new.posted_lng - s.lng) / 2), 2)));
  if d > 200 then raise exception 'Nicht vor Ort (% m entfernt)', round(d); end if;
  new.created_at := now();
  new.expires_at := now() + interval '24 hours';
  return new;
end $$;
revoke execute on function public.check_moment_on_site() from public, anon, authenticated;

create trigger moments_on_site before insert on public.moments
  for each row execute function public.check_moment_on_site();

-- Freunde finden: Nutzernamen-Suche braucht einen Index
create index if not exists profiles_username_idx on public.profiles (username);

