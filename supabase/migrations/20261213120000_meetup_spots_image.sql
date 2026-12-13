-- Aktivitäten: wie viele gesucht werden (Plätze) und ein optionales Foto (Belal 13.12.).
alter table public.meetups
  add column if not exists spots_needed smallint check (spots_needed between 1 and 20),
  add column if not exists image_url text check (image_url is null or public.url_ok(image_url));

-- Volle Aktivität: keine weiteren Zusagen (wie event_full bei Events).
create or replace function public.meetup_not_full() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  need int;
  have int;
begin
  select spots_needed into need from public.meetups where id = new.meetup_id;
  if need is null then return new; end if;
  select count(*) into have from public.meetup_joins
   where meetup_id = new.meetup_id and coalesce(status, 'going') = 'going';
  if have >= need then raise exception 'meetup_full'; end if;
  return new;
end $$;

drop trigger if exists meetup_joins_not_full on public.meetup_joins;
create trigger meetup_joins_not_full before insert on public.meetup_joins
  for each row execute function public.meetup_not_full();
