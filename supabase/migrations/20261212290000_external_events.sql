-- Externe Events (Ticketmaster) als offizielle Events an einem Spot.
-- Die Edge Function events-sync legt den Spot (Veranstaltungsort) über Google Places an,
-- daher bleibt spot_id Pflicht. Externe Events haben keinen Host.

alter table public.events
  add column if not exists source text not null default 'user',
  add column if not exists external_id text,
  add column if not exists venue_external_id text,
  add column if not exists ticket_url text,
  add column if not exists image_url text,
  add column if not exists category text,      -- konzert, sport, kultur, comedy, party, sonstiges
  add column if not exists price_text text,     -- z. B. "ab 29 €"
  add column if not exists synced_at timestamptz;

alter table public.events drop constraint if exists events_source_check;
alter table public.events add constraint events_source_check check (source in ('user', 'ticketmaster'));

alter table public.events alter column host_id drop not null;

-- Titel externer Events sind oft länger.
alter table public.events drop constraint if exists events_title_check;
alter table public.events add constraint events_title_check check (
  char_length(title) between 2 and (case when source = 'user' then 80 else 200 end));

-- Nutzer-Events brauchen einen Host, externe eine ID.
alter table public.events drop constraint if exists events_source_fields;
alter table public.events add constraint events_source_fields check (
  (source = 'user' and host_id is not null and external_id is null)
  or (source <> 'user' and external_id is not null));

alter table public.events drop constraint if exists events_external_unique;
alter table public.events add constraint events_external_unique unique (source, external_id);
create index if not exists events_venue_idx on public.events(source, venue_external_id) where venue_external_id is not null;

-- Nutzer legen nur eigene 'user'-Events an; externe schreibt nur events-sync (Service-Rolle).
drop policy if exists events_insert on public.events;
create policy events_insert on public.events for insert to authenticated with check (
  source = 'user' and host_id = auth.uid() and public.is_adult()
  and (group_id is null or public.is_group_member(group_id)));

-- Eigene Events dürfen nicht zu "offiziellen" umgebaut werden.
drop policy if exists events_update on public.events;
create policy events_update on public.events for update using (host_id = auth.uid())
  with check (host_id = auth.uid() and source = 'user' and external_id is null);

-- Täglich 5:07 Uhr (UTC) Events für München holen. Gleiches Geheimnis wie push-dispatch.
create or replace function public.events_sync_cron() returns void
language plpgsql security definer set search_path = public, vault, net as $$
declare sec text;
begin
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_hook_secret';
  perform net.http_post(
    url := 'https://udawplxnzxhichyrjtii.supabase.co/functions/v1/events-sync',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', sec),
    timeout_milliseconds := 60000
  );
end $$;
revoke execute on function public.events_sync_cron() from public, anon, authenticated;

select cron.unschedule('events-sync') where exists (select 1 from cron.job where jobname = 'events-sync');
select cron.schedule('events-sync', '7 5 * * *', 'select public.events_sync_cron()');
