-- Mehrtägige Events (Märkte, Oktoberfest): Öffnungszeiten je Wochentag.
-- hours = [{"d":[1,2,3,4,5,6,7],"from":"11:00","to":"21:00"}], d = ISO-Wochentag (1 = Mo).
-- "to" kleiner als "from" heißt: bis nach Mitternacht.
alter table public.events add column if not exists hours jsonb;
alter table public.events drop constraint if exists events_hours_check;
alter table public.events add constraint events_hours_check
  check (hours is null or jsonb_typeof(hours) = 'array');

-- Quelle 'dale': von dale kuratierte große Events (dale-Tipp).
alter table public.events drop constraint if exists events_source_check;
alter table public.events add constraint events_source_check
  check (source in ('user', 'ticketmaster', 'destination_one', 'dale'));
