-- 15.12.: Postfach seitenweise. Vorher baute die App die Chat-Liste aus den
-- letzten 300 Nachrichten: ältere Unterhaltungen fielen raus, Ungelesen-Zahlen
-- stimmten ab dann nicht mehr. Jetzt eine Zeile je Gesprächspartner.
-- security invoker: es gelten die normalen RLS-Regeln von direct_messages.
create or replace function public.my_conversations(p_offset int default 0, p_limit int default 50)
returns table(partner_id uuid, id uuid, body text, created_at timestamptz, read_at timestamptz,
              sender_id uuid, unread int, i_sent boolean)
language sql stable security invoker set search_path = public as $$
  with mine as (
    select d.id, d.body, d.created_at, d.read_at, d.sender_id,
           case when d.sender_id = auth.uid() then d.recipient_id else d.sender_id end as partner
    from public.direct_messages d
    where auth.uid() is not null and (d.sender_id = auth.uid() or d.recipient_id = auth.uid())
  ),
  last as (
    select distinct on (m.partner) m.partner, m.id, m.body, m.created_at, m.read_at, m.sender_id
    from mine m order by m.partner, m.created_at desc
  ),
  agg as (
    select m.partner,
           (count(*) filter (where m.sender_id <> auth.uid() and m.read_at is null))::int as unread,
           bool_or(m.sender_id = auth.uid()) as i_sent
    from mine m group by m.partner
  )
  select l.partner, l.id, l.body, l.created_at, l.read_at, l.sender_id, a.unread, a.i_sent
  from last l join agg a on a.partner = l.partner
  order by l.created_at desc
  offset greatest(p_offset, 0)
  limit least(greatest(p_limit, 1), 100);
$$;

revoke all on function public.my_conversations(int, int) from public, anon;
grant execute on function public.my_conversations(int, int) to authenticated;
