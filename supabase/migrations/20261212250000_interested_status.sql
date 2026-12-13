-- "Interessiert" / "Ich gehe hin" auch für Aktivitäten (meetups).
-- event_attendees.status kennt 'going'/'interested' bereits.
alter table public.meetup_joins
  add column if not exists status text not null default 'going'
  check (status in ('going','interested'));

-- Eigene Zeile von "interessiert" auf "gehe hin" umstellen dürfen.
drop policy if exists meetup_joins_update on public.meetup_joins;
create policy meetup_joins_update on public.meetup_joins for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and public.is_adult());

-- Push an Veranstalter nur bei echter Zusage (auch beim Wechsel interessiert -> gehe hin).
drop trigger if exists push_meetup_joins on public.meetup_joins;
create trigger push_meetup_joins after insert or update of status on public.meetup_joins
  for each row when (new.status = 'going') execute function public.push_enqueue();
