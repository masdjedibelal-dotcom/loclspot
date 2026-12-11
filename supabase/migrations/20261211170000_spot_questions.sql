-- "Frag vor Ort": Fragen an Leute, die gerade an einem Spot sind (3 h gültig)
create table public.spot_questions (
  id uuid primary key default gen_random_uuid(),
  spot_id uuid not null references public.spots(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 3 and 200),
  created_at timestamptz not null default now()
);
create index on public.spot_questions (spot_id, created_at desc);

create table public.spot_answers (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.spot_questions(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 200),
  created_at timestamptz not null default now()
);
create index on public.spot_answers (question_id, created_at);

alter table public.spot_questions enable row level security;
alter table public.spot_answers enable row level security;

create policy "fragen lesen" on public.spot_questions for select to authenticated using (true);
create policy "eigene frage" on public.spot_questions for insert to authenticated with check (user_id = auth.uid());
create policy "eigene frage loeschen" on public.spot_questions for delete to authenticated using (user_id = auth.uid());

create policy "antworten lesen" on public.spot_answers for select to authenticated using (true);
-- Antworten nur, wer in den letzten 2 h an diesem Spot eingecheckt hat
create policy "antwort vor ort" on public.spot_answers for insert to authenticated with check (
  user_id = auth.uid() and exists (
    select 1 from public.spot_visits v
    join public.spot_questions q on q.id = spot_answers.question_id
    where v.user_id = auth.uid() and v.spot_id = q.spot_id
      and v.checked_in_at > now() - interval '2 hours'
  )
);
create policy "eigene antwort loeschen" on public.spot_answers for delete to authenticated using (user_id = auth.uid());
