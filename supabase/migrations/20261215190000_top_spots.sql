-- Top Spots München (Belal 15.12. abends): von Hand ausgewählte Aushängeschilder
-- je Kategorie. Die App zeigt in "Top Spots" (Home-Blatt, Entdecken) zuerst
-- diese Orte, sofern sie gerade offen sind und zur Tageszeit passen. Bis dale
-- ein eigenes Ranking aus Leuten und Aktivitäten hat, ist das die Basis.

create table if not exists public.top_spots (
  spot_id uuid primary key references public.spots(id) on delete cascade,
  category text not null check (category in ('cafe','food','bar','nightlife','culture','outdoor','sport')),
  rank smallint not null,
  added_at timestamptz not null default now()
);
alter table public.top_spots enable row level security;
drop policy if exists top_spots_read on public.top_spots;
create policy top_spots_read on public.top_spots for select using (true);
grant select on public.top_spots to anon, authenticated;

-- Fehlende Orte anlegen (Koordinaten/Wikidata aus OSM; Blitz von Hand).
insert into public.spots (osm_id, name, category, kind, kind_label, address, opening_hours, website, fame, chain, wikidata, city, lat, lng)
select v.* from (values
  ('dale:marienplatz', 'Marienplatz', 'culture', 'tourist_attraction', 'Platz', 'Marienplatz', '24/7', null, 3::smallint, false, null, 'München', 48.13724, 11.57549),
  ('dale:viktualienmarkt', 'Viktualienmarkt', 'food', 'food_court', 'Markt', 'Viktualienmarkt', 'Mo-Sa 08:00-20:00', 'https://www.viktualienmarkt-muenchen.de', 3::smallint, false, null, 'München', 48.13513, 11.57620),
  ('a11281615', 'Königsplatz', 'culture', 'tourist_attraction', 'Platz', 'Königsplatz', '24/7', null, 3::smallint, false, 'Q561084', 'München', 48.14591, 11.565307),
  ('w164084344', 'Olympiaturm', 'outdoor', 'observation_deck', 'Aussichtsturm', 'Spiridon-Louis-Ring 7', 'Mo-Su 09:00-23:00', 'https://www.olympiapark.de', 3::smallint, false, 'Q599148', 'München', 48.174423, 11.553753),
  ('dale:blitz', 'Blitz', 'nightlife', 'night_club', 'Club', 'Museumsinsel 1', null, 'https://blitz.club', 3::smallint, false, null, 'München', 48.13110, 11.58120)
) as v(osm_id, name, category, kind, kind_label, address, opening_hours, website, fame, chain, wikidata, city, lat, lng)
where not exists (select 1 from public.spots s where s.osm_id = v.osm_id);

-- Marienplatz bekommt das Foto vom Neuen Rathaus (steht am Platz).
update public.spots m set photo_url = r.photo_url, photo_credit = r.photo_credit, photo_license = r.photo_license,
  photo_page = r.photo_page, photo_source = r.photo_source, photo_checked_at = now()
from public.spots r
where m.osm_id = 'dale:marienplatz' and m.photo_url is null and r.name = 'Neues Rathaus' and r.photo_url is not null and not r.hidden;

-- Auswahl: (Kategorie, Rang, exakter Name). Gibt es den Namen mehrfach, gewinnt
-- die Zeile, die in Listen steckt, dann mit Google-ID, mit Foto, bekannter.
create temporary table _top(cat text, rk int, nm text);
insert into _top values
  ('outdoor',1,'Englischer Garten'),('outdoor',2,'Schlosspark Nymphenburg'),('outdoor',3,'Olympiapark'),('outdoor',4,'Olympiaturm'),
  ('outdoor',5,'Hofgarten'),('outdoor',6,'Westpark'),('outdoor',7,'Flaucher'),('outdoor',8,'Luitpoldpark'),('outdoor',9,'Eisbachwelle'),
  ('outdoor',10,'Botanischer Garten München-Nymphenburg'),('outdoor',11,'Königlicher Hirschgarten'),
  ('culture',1,'Marienplatz'),('culture',2,'Frauenkirche'),('culture',3,'St. Peter'),('culture',4,'Residenz'),('culture',5,'Schloss Nymphenburg'),
  ('culture',6,'Feldherrnhalle'),('culture',7,'Theatinerkirche St. Kajetan'),('culture',8,'Monopteros'),('culture',9,'Chinesischer Turm'),
  ('culture',10,'Königsplatz'),('culture',11,'Sankt Johann Nepomuk'),('culture',12,'BMW Welt'),('culture',13,'Deutsches Museum'),
  ('culture',14,'Pinakothek der Moderne'),('culture',15,'Alte Pinakothek'),('culture',16,'Museum Brandhorst'),('culture',17,'Lenbachhaus'),
  ('culture',18,'Haus der Kunst'),('culture',19,'BMW Museum'),('culture',20,'Glyptothek'),('culture',21,'Bayerisches Nationaltheater'),
  ('culture',22,'Residenztheater'),('culture',23,'Münchner Kammerspiele | Schauspielhaus'),('culture',24,'Staatstheater am Gärtnerplatz'),
  ('culture',25,'Isarphilharmonie'),('culture',26,'Museum Lichtspiele'),('culture',27,'Astor Film Lounge im ARRI'),('culture',28,'Theatiner Filmkunst'),
  ('food',1,'Hofbräuhaus'),('food',2,'Augustiner Stammhaus'),('food',3,'Viktualienmarkt'),('food',4,'Augustiner-Keller'),('food',5,'Löwenbräukeller'),
  ('food',6,'Hofbräukeller'),('food',7,'Wirtshaus Ayingers'),('food',8,'Weisses Bräuhaus'),('food',9,'Haxnbauer'),('food',10,'Andechser am Dom'),
  ('food',11,'Brenner'),('food',12,'Paulaner Bräuhaus'),('food',13,'Tantris'),
  ('cafe',1,'Schmalznudel Cafe Frischhut'),('cafe',2,'Cafe Luitpold - Palmengarten'),('cafe',3,'Café Dallmayr'),('cafe',4,'Tambosi Hofgarten'),
  ('cafe',5,'Conditorei und Café Kreutzkamm'),('cafe',6,'Man vs Machine'),('cafe',7,'Ruffini'),('cafe',8,'Café Glockenspiel'),
  ('bar',1,'Schumann''s'),('bar',2,'Goldene Bar im Haus der Kunst'),('bar',3,'Zephyr Bar'),('bar',4,'Bar Gabanyi'),('bar',5,'Schelling-Salon'),
  ('bar',6,'Alter Simpl'),('bar',7,'Café Kosmos'),('bar',8,'Pusser''s'),('bar',9,'Trisoux'),('bar',10,'Mahjong Roof Garden'),
  ('nightlife',1,'P1'),('nightlife',2,'Blitz'),('nightlife',3,'Rote Sonne'),('nightlife',4,'Bahnwärter Thiel'),('nightlife',5,'Jazzclub Unterfahrt'),
  ('nightlife',6,'Pacha'),('nightlife',7,'Backstage'),('nightlife',8,'Milla Club'),('nightlife',9,'Neuraum'),
  ('sport',1,'Müllersches Volksbad'),('sport',2,'Olympia-Schwimmhalle'),('sport',3,'Dantebad – Winter-Warmfreibad und Sauna'),
  ('sport',4,'Prinzregentenbad und Prinzregentenstadion'),('sport',5,'Michaelibad (Hallenbad)'),('sport',6,'Boulderwelt München West');

create temporary table _pick as
select distinct on (t.nm) t.cat, t.rk, t.nm, s.id, s.lat, s.lng
from _top t join public.spots s on s.name = t.nm and not s.hidden
order by t.nm,
  (select count(*) from public.list_spots ls where ls.spot_id = s.id) desc,
  (s.google_place_id is not null) desc, (s.photo_url is not null) desc, s.fame desc,
  (s.category = t.cat) desc, s.created_at;

-- Doppelte Zeilen desselben Orts (gleicher Name, < 200 m, in keiner Liste) ausblenden;
-- vorher ein vorhandenes Foto auf die gewählte Zeile übernehmen.
update public.spots k set photo_url = d.photo_url, photo_credit = d.photo_credit, photo_license = d.photo_license,
  photo_page = d.photo_page, photo_source = d.photo_source, photo_checked_at = d.photo_checked_at
from _pick p, public.spots d
where k.id = p.id and k.photo_url is null and d.name = p.nm and d.id <> p.id and d.photo_url is not null and not d.hidden
  and abs(d.lat - p.lat) < 0.002 and abs(d.lng - p.lng) < 0.003;

update public.spots d set hidden = true
from _pick p
where d.name = p.nm and d.id <> p.id and not d.hidden
  and abs(d.lat - p.lat) < 0.002 and abs(d.lng - p.lng) < 0.003
  and not exists (select 1 from public.list_spots ls where ls.spot_id = d.id);

delete from public.top_spots;
insert into public.top_spots (spot_id, category, rank)
select id, cat, rk from _pick;

-- Kategorie/Art passend zur Auswahl (wirkt auch in älteren App-Builds), und
-- Top Spots zählen als bekannt.
update public.spots s set category = p.cat, fame = 3
from _pick p where s.id = p.id;

update public.spots s set kind = v.kind, kind_label = v.label
from _pick p, (values
  ('Goldene Bar im Haus der Kunst','cocktail_bar','Bar'),
  ('Alter Simpl','pub','Kneipe'),
  ('Mahjong Roof Garden','cocktail_bar','Rooftop-Bar'),
  ('Café Glockenspiel','cafe','Café'),
  ('Bahnwärter Thiel','night_club','Club & Kultur'),
  ('Jazzclub Unterfahrt','jazz_club','Jazzclub'),
  ('Eisbachwelle','park','Surfwelle'),
  ('Müllersches Volksbad','swimming_pool','Hallenbad'),
  ('Olympia-Schwimmhalle','swimming_pool','Hallenbad'),
  ('Michaelibad (Hallenbad)','swimming_pool','Hallenbad'),
  ('Prinzregentenbad und Prinzregentenstadion','swimming_pool','Freibad, im Winter Eisbahn'),
  ('Dantebad – Winter-Warmfreibad und Sauna','swimming_pool','Warmfreibad')
) as v(nm, kind, label)
where s.id = p.id and p.nm = v.nm;

-- Wikidata allein macht eine Bar/ein Café/einen Club/Sportverein nicht zum Top
-- Spot (vorher: Filmcasino, Bumsvoll Bar, TSV Milbertshofen ganz oben).
update public.spots s set fame = 2
where s.fame = 3 and s.category in ('bar','cafe','nightlife','sport')
  and not exists (select 1 from public.top_spots t where t.spot_id = s.id);

drop table _pick;
drop table _top;
