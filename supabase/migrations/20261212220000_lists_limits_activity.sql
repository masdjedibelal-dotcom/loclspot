-- Listen: feste Grenzen (auch serverseitig) und Aktivitäts-Feed ("Glocke").
-- Bearbeiten darf bereits nur, wer die Liste erstellt hat (lists_write /
-- list_spots_write prüfen owner_id = auth.uid()).

-- 1) Längen -----------------------------------------------------------------
alter table public.lists add constraint lists_title_len check (char_length(title) <= 60) not valid;
alter table public.lists add constraint lists_desc_len check (description is null or char_length(description) <= 280) not valid;
alter table public.list_spots add constraint list_spots_note_len check (note is null or char_length(note) <= 280) not valid;
alter table public.list_spots add constraint list_spots_media_max check (media is null or jsonb_array_length(media) <= 6) not valid;
alter table public.lists validate constraint lists_title_len;
alter table public.lists validate constraint lists_desc_len;
alter table public.list_spots validate constraint list_spots_note_len;
alter table public.list_spots validate constraint list_spots_media_max;

-- 2) Anzahl: 50 Listen pro Person, 50 Spots pro Liste --------------------------
create or replace function public.list_limits() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'lists' then
    if (select count(*) from lists where owner_id = new.owner_id) >= 50 then
      raise exception 'Höchstens 50 Listen pro Person';
    end if;
  else
    if (select count(*) from list_spots where list_id = new.list_id) >= 50 then
      raise exception 'Höchstens 50 Spots pro Liste';
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.list_limits() from public, anon, authenticated;
create trigger lists_limit before insert on public.lists
  for each row execute function public.list_limits();
create trigger list_spots_limit before insert on public.list_spots
  for each row execute function public.list_limits();

-- 3) Aktivität für mich (Glocke) ----------------------------------------------
-- Neue Follower, Zusagen zu meinen Aktivitäten, Reaktionen auf meine Momente,
-- neue Spots in Listen, denen ich folge. Nichts von blockierten Personen.
create or replace function public.my_activity(p_since timestamptz default now() - interval '30 days')
returns table (kind text, at timestamptz, actor_id uuid, ref_id uuid, spot_id uuid, label text)
language sql stable security definer set search_path = public as $$
  with me as (select auth.uid() as id)
  select * from (
    select 'follow'::text, f.created_at, f.follower_id, null::uuid, null::uuid, null::text
      from follows f, me where f.followee_id = me.id and f.created_at >= p_since
    union all
    select 'join', j.created_at, j.user_id, m.id, m.spot_id, coalesce(m.activity, m.note)
      from meetup_joins j join meetups m on m.id = j.meetup_id, me
      where m.host_id = me.id and j.user_id <> me.id and j.created_at >= p_since
    union all
    select 'reaction', r.created_at, r.user_id, mo.id, mo.spot_id, r.emoji
      from moment_reactions r join moments mo on mo.id = r.moment_id, me
      where mo.author_id = me.id and r.user_id <> me.id and r.created_at >= p_since
    union all
    select 'list_spot', ls.added_at, l.owner_id, l.id, ls.spot_id, l.title
      from list_follows lf join lists l on l.id = lf.list_id join list_spots ls on ls.list_id = l.id, me
      where lf.user_id = me.id and l.owner_id <> me.id and ls.added_at >= greatest(p_since, lf.created_at)
  ) a(kind, at, actor_id, ref_id, spot_id, label)
  where auth.uid() is not null and not public.is_blocked(a.actor_id)
  order by a.at desc
  limit 100
$$;
revoke execute on function public.my_activity(timestamptz) from public, anon;
grant execute on function public.my_activity(timestamptz) to authenticated;
