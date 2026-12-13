-- Offene Tourismus-Events (destination.one Open Data, u. a. BayernCloud/München Tourismus).
-- Lizenzen je Eintrag CC0 / CC BY / CC BY-SA: Quellenangabe steht in attribution.
alter table public.events drop constraint if exists events_source_check;
alter table public.events add constraint events_source_check
  check (source in ('user', 'ticketmaster', 'destination_one'));
alter table public.events add column if not exists attribution text;
