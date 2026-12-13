-- Prüft die Datenschutz-Regeln (P0). Läuft komplett in einer Transaktion und ändert nichts:
-- im Supabase-SQL-Editor ausführen. Jede Prüfung wirft einen Fehler, wenn eine Regel nicht greift.
begin;

-- Zwei Test-Profile nehmen (Demo-Bots), die sich nicht gegenseitig folgen.
create temp table t_ids on commit drop as
  select (select id from public.profiles where is_demo order by id limit 1) as a,
         (select id from public.profiles where is_demo order by id offset 1 limit 1) as b;
grant select on t_ids to anon, authenticated;
delete from public.follows where (follower_id, followee_id) in (select a, b from t_ids union select b, a from t_ids);
insert into public.spot_visits (user_id, spot_id, last_visit_at, checked_in_at)
  select b, (select id from public.spots limit 1), now(), now() from t_ids
  on conflict (user_id, spot_id) do update set checked_in_at = now();

-- 1) Gäste: keine GPS-Spalten, keine Check-ins
set local role anon;
do $$ begin
  begin
    perform posted_lat from public.moments limit 1;
    raise exception 'FEHLER: Gast kann posted_lat lesen';
  exception when insufficient_privilege then null; end;
  if (select count(*) from public.spot_visits) > 0 then raise exception 'FEHLER: Gast sieht Check-ins'; end if;
  if (select count(*) from public.spot_live_stats(array(select id from public.spots limit 5))) <> 5 then
    raise exception 'FEHLER: spot_live_stats liefert keine Zahlen'; end if;
end $$;
reset role;

-- 2) Angemeldet als A: Check-ins von B (kein Freund) unsichtbar
select set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true) from t_ids;
set local role authenticated;
do $$ begin
  begin
    perform posted_lng from public.moments limit 1;
    raise exception 'FEHLER: Nutzer kann posted_lng lesen';
  exception when insufficient_privilege then null; end;
  if exists (select 1 from public.spot_visits where user_id = (select b from t_ids)) then
    raise exception 'FEHLER: Fremde Check-ins sichtbar'; end if;
  if exists (select 1 from public.spot_plans where user_id = (select b from t_ids)) then
    raise exception 'FEHLER: Fremde Pläne sichtbar'; end if;
end $$;
reset role;

-- 3) Freunde (folgen sich gegenseitig): Check-ins sichtbar
insert into public.follows (follower_id, followee_id) select a, b from t_ids union all select b, a from t_ids;
set local role authenticated;
do $$ begin
  if not exists (select 1 from public.spot_visits where user_id = (select b from t_ids)) then
    raise exception 'FEHLER: Freund sieht Check-in nicht'; end if;
end $$;
reset role;

-- 4) Nachrichtenanfrage: ohne Folgen nur eine Nachricht, bis geantwortet wird
delete from public.follows where (follower_id, followee_id) in (select a, b from t_ids union select b, a from t_ids);
delete from public.direct_messages where (sender_id, recipient_id) in (select a, b from t_ids union select b, a from t_ids);
set local role authenticated;
insert into public.direct_messages (sender_id, recipient_id, body) select a, b, 'Hallo' from t_ids;
do $$ begin
  begin
    insert into public.direct_messages (sender_id, recipient_id, body) select a, b, 'Noch was' from t_ids;
    raise exception 'FEHLER: Zweite Nachricht ohne Antwort erlaubt';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

select 'Alle Datenschutz-Prüfungen bestanden' as ergebnis;
rollback;
