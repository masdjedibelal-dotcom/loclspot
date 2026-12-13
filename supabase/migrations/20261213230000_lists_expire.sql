-- Saisonlisten (z. B. "Winter in München" von dale) laufen von selbst ab.
alter table public.lists add column if not exists expires_at timestamptz;

-- Täglich um 4:05 Uhr (bereits eingespielt am 12.12.) abgelaufene Listen auf privat stellen (gilt auch für alte App-Builds).
select cron.schedule('lists-expire', '5 3 * * *',
  $$update public.lists set is_public = false where is_public and expires_at is not null and expires_at < now()$$);
