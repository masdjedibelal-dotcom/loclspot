-- Vorschau für geteilte Aktivitäts-Links (Website /a/{id}), ohne Login lesbar.
-- STAND: eingespielt am 13.12.2026 (Migration share_meetup, Freigabe Belal). Rückgängig: drop function public.share_meetup(uuid);
-- Gibt nur das Nötigste zurück: Aktivität, Zeit, Notiz, Bild, Plätze, Zusagen,
-- Vorname des Hosts, Gruppenname nur bei öffentlichen Gruppen ohne "Nur für Frauen".
-- Keine Spot-Namen (Google-Daten werden nicht gespeichert), keine Koordinaten, keine Profilbilder.
create or replace function public.share_meetup(p_id uuid)
returns table (
  activity text,
  starts_at timestamptz,
  note text,
  image_url text,
  spots_needed smallint,
  going int,
  host_name text,
  group_name text,
  city text
)
language sql
stable
security definer
set search_path = public
as $$
  select m.activity,
         m.starts_at,
         m.note,
         m.image_url,
         m.spots_needed,
         (select count(*)::int from public.meetup_joins j where j.meetup_id = m.id and j.status = 'going'),
         split_part(coalesce(nullif(trim(p.display_name), ''), p.username), ' ', 1),
         g.name,
         nullif(s.city, '')
    from public.meetups m
    join public.profiles p on p.id = m.host_id
    left join public.groups g on g.id = m.group_id
    left join public.spots s on s.id = m.spot_id
   where m.id = p_id
     and m.expires_at > now()
     and (m.group_id is null or (g.is_public and not coalesce(g.women_only, false)));
$$;

revoke all on function public.share_meetup(uuid) from public;
grant execute on function public.share_meetup(uuid) to anon, authenticated;
