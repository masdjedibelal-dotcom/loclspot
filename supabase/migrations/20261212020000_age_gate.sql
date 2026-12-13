-- P0 Jugendschutz (12.12.): dale ist ab 18. Geburtsdatum privat speichern, Mitmachen nur für Erwachsene.
-- Einspielen zusammen mit dem Build, der die Altersabfrage hat (ältere Builds können sonst nicht mehr posten).
-- Demo-Bots schreiben mit der Service-Rolle und sind davon nicht betroffen.

create table if not exists public.user_private (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  birthdate date not null check (birthdate > date '1900-01-01' and birthdate <= current_date),
  created_at timestamptz not null default now()
);
alter table public.user_private enable row level security;
-- Nur selbst lesen und einmal eintragen; ändern geht nicht (sonst könnte man es nach einer Absage einfach neu versuchen).
create policy user_private_read on public.user_private for select to authenticated using (user_id = auth.uid());
create policy user_private_insert on public.user_private for insert to authenticated with check (user_id = auth.uid());

create or replace function public.is_adult() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_private
                 where user_id = auth.uid() and birthdate <= (current_date - interval '18 years')::date);
$$;

-- Mitmachen (posten, schreiben, Treffen, fragen) nur ab 18
drop policy if exists moments_insert on public.moments;
create policy moments_insert on public.moments for insert to authenticated
  with check (author_id = auth.uid() and public.is_adult());

drop policy if exists "dm senden" on public.direct_messages;
create policy "dm senden" on public.direct_messages for insert to authenticated with check (
  sender_id = auth.uid()
  and public.is_adult()
  and not public.is_blocked(recipient_id)
  and (
    exists (select 1 from public.follows f where f.follower_id = recipient_id and f.followee_id = auth.uid())
    or exists (select 1 from public.direct_messages d where d.sender_id = recipient_id and d.recipient_id = auth.uid())
    or not exists (select 1 from public.direct_messages d where d.sender_id = auth.uid() and d.recipient_id = direct_messages.recipient_id)
  ));

drop policy if exists "gruppe schreiben" on public.group_messages;
create policy "gruppe schreiben" on public.group_messages for insert to authenticated
  with check (user_id = auth.uid() and public.is_group_member(group_id) and public.is_adult());

drop policy if exists meetups_insert on public.meetups;
create policy meetups_insert on public.meetups for insert to authenticated
  with check (host_id = auth.uid() and public.is_adult());

drop policy if exists meetup_joins_insert on public.meetup_joins;
create policy meetup_joins_insert on public.meetup_joins for insert to authenticated
  with check (user_id = auth.uid() and public.is_adult());

drop policy if exists "eigene frage" on public.spot_questions;
create policy "eigene frage" on public.spot_questions for insert to authenticated
  with check (user_id = auth.uid() and public.is_adult());

drop policy if exists "antwort vor ort" on public.spot_answers;
create policy "antwort vor ort" on public.spot_answers for insert to authenticated with check (
  user_id = auth.uid() and public.is_adult() and exists (
    select 1 from public.spot_questions q
    where q.id = spot_answers.question_id and public.checked_in_recently(q.spot_id)));
