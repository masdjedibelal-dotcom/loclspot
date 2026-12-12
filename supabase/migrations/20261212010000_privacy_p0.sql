-- P0 Datenschutz (12.12.): Standort und Anwesenheit nicht mehr für Fremde lesbar,
-- Nachrichtenanfragen statt offener DMs, mehr Meldegründe, gemeldete Inhalte ausblenden.

-- ───────── Hilfsfunktionen ─────────
-- Freunde = folgen sich gegenseitig.
create or replace function public.is_friend(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.follows a
                 join public.follows b on b.follower_id = a.followee_id and b.followee_id = a.follower_id
                 where a.follower_id = auth.uid() and a.followee_id = other);
$$;

-- Ab 3 offenen Meldungen von verschiedenen Leuten ist ein Inhalt ausgeblendet, bis jemand ihn prüft.
create or replace function public.is_hidden(kind text, target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select count(distinct reporter_id) >= 3 from public.reports
  where target_type = kind and target_id = target and status = 'open';
$$;

-- Eingecheckt in den letzten 2 h (für "Frag vor Ort").
create or replace function public.checked_in_recently(spot uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.spot_visits
                 where user_id = auth.uid() and spot_id = spot and checked_in_at > now() - interval '2 hours');
$$;

-- ───────── Momente: exakte Koordinaten nur noch für die Prüfung im Trigger ─────────
revoke select on public.moments from anon, authenticated;
grant select (id, author_id, spot_id, event_id, media_path, media_type, caption, created_at, expires_at, media_credit)
  on public.moments to anon, authenticated;

drop policy if exists moments_read on public.moments;
create policy moments_read on public.moments for select using (
  author_id = auth.uid()
  or (expires_at > now() and not public.is_blocked(author_id) and not public.is_hidden('moment', id)));

-- ───────── Check-ins: nur eigene und die von Freunden ─────────
drop policy if exists visits_read on public.spot_visits;
create policy visits_read on public.spot_visits for select to authenticated
  using (user_id = auth.uid() or public.is_friend(user_id));

-- "Frag vor Ort" prüft den Check-in jetzt über die Funktion (eigene Zeile, unabhängig von Leserechten).
drop policy if exists "antwort vor ort" on public.spot_answers;
create policy "antwort vor ort" on public.spot_answers for insert to authenticated with check (
  user_id = auth.uid() and exists (
    select 1 from public.spot_questions q
    where q.id = spot_answers.question_id and public.checked_in_recently(q.spot_id)));

-- ───────── "Ich komm vorbei": Namen nur für Freunde ─────────
drop policy if exists "plans lesen" on public.spot_plans;
create policy "plans lesen" on public.spot_plans for select to authenticated
  using (user_id = auth.uid() or public.is_friend(user_id));

-- Zahlen für alle (ohne Namen): wie viele sind gerade da, wie viele kommen gleich.
create or replace function public.spot_live_stats(p_spot_ids uuid[])
returns table (spot_id uuid, live int, coming int)
language sql stable security definer set search_path = public as $$
  select s.id,
    (select count(*)::int from public.spot_visits v where v.spot_id = s.id and v.checked_in_at > now() - interval '2 hours'),
    (select count(*)::int from public.spot_plans p where p.spot_id = s.id and p.arrive_at > now() - interval '30 minutes')
  from unnest(p_spot_ids[1:100]) as s(id);
$$;
grant execute on function public.spot_live_stats(uuid[]) to anon, authenticated;

-- Empfehlungen (Zitat) von Leuten, denen man folgt, ohne Zeitpunkte.
create or replace function public.spot_recommendations(p_spot uuid, p_people uuid[])
returns table (user_id uuid, quote text, recommended boolean)
language sql stable security definer set search_path = public as $$
  select v.user_id, v.quote, v.recommended from public.spot_visits v
  where v.spot_id = p_spot and v.user_id = any(p_people[1:200])
    and (v.quote is not null or v.recommended or v.user_id = auth.uid() or public.is_friend(v.user_id))
    and not public.is_blocked(v.user_id)
  limit 20;
$$;
grant execute on function public.spot_recommendations(uuid, uuid[]) to authenticated;

-- ───────── Direktnachrichten: Anfrage statt offenes Postfach ─────────
-- Wer dir nicht folgt, kann dir eine erste Nachricht schicken. Weitere erst, wenn du antwortest oder zurückfolgst.
drop policy if exists "dm senden" on public.direct_messages;
create policy "dm senden" on public.direct_messages for insert to authenticated with check (
  sender_id = auth.uid()
  and not public.is_blocked(recipient_id)
  and (
    exists (select 1 from public.follows f where f.follower_id = recipient_id and f.followee_id = auth.uid())
    or exists (select 1 from public.direct_messages d where d.sender_id = recipient_id and d.recipient_id = auth.uid())
    or not exists (select 1 from public.direct_messages d where d.sender_id = auth.uid() and d.recipient_id = direct_messages.recipient_id)
  ));

-- Blockierte sehen keine Nachrichten mehr voneinander.
drop policy if exists "eigene dms lesen" on public.direct_messages;
create policy "eigene dms lesen" on public.direct_messages for select to authenticated
  using (auth.uid() in (sender_id, recipient_id)
         and not public.is_blocked(case when sender_id = auth.uid() then recipient_id else sender_id end));

-- ───────── Melden: mehr Arten, Gruppen-Nachrichten ausblenden ─────────
alter table public.reports drop constraint if exists reports_target_type_check;
alter table public.reports add constraint reports_target_type_check check (target_type in
  ('moment', 'profile', 'event', 'group', 'list', 'group_message', 'direct_message', 'meetup', 'question', 'answer'));
create index if not exists reports_target_idx on public.reports (target_type, target_id) where status = 'open';

drop policy if exists "gruppe lesen" on public.group_messages;
create policy "gruppe lesen" on public.group_messages for select to authenticated
  using (public.is_group_member(group_id) and not public.is_blocked(user_id) and not public.is_hidden('group_message', id));

drop policy if exists meetups_read on public.meetups;
create policy meetups_read on public.meetups for select to authenticated
  using (starts_at > now() - interval '3 hours' and not public.is_blocked(host_id) and not public.is_hidden('meetup', id));

-- Übersicht für die Moderation im Supabase-Dashboard (nur mit Service-Rolle lesbar).
create or replace view public.moderation_queue with (security_invoker = true) as
  select r.target_type, r.target_id, count(*) as reports, count(distinct r.reporter_id) as reporters,
         min(r.created_at) as first_report, max(r.created_at) as last_report,
         string_agg(distinct r.reason, ' | ') as reasons,
         public.is_hidden(r.target_type, r.target_id) as hidden
  from public.reports r where r.status = 'open'
  group by r.target_type, r.target_id
  order by count(distinct r.reporter_id) desc, max(r.created_at) desc;
revoke all on public.moderation_queue from anon, authenticated;

-- ───────── Tageslimits für teure Edge Functions (Google, Claude) ─────────
create table if not exists public.function_usage (
  key text not null,
  fn text not null,
  day date not null default current_date,
  calls int not null default 0,
  primary key (key, fn, day)
);
alter table public.function_usage enable row level security;
-- keine Policies: nur die Service-Rolle (Edge Functions) schreibt hier

create or replace function public.rate_hit(p_key text, p_fn text, p_max int) returns boolean
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into public.function_usage (key, fn, calls) values (p_key, p_fn, 1)
  on conflict (key, fn, day) do update set calls = function_usage.calls + 1
  returning calls into n;
  return n <= p_max;
end $$;
revoke execute on function public.rate_hit(text, text, int) from public, anon, authenticated;
