-- Umbau "Aktivitäten zuerst" (Belal 13.12.: "spalten ja").
-- spots.hidden: Ort taucht in Feed, Karte und Listen nicht auf (Ketten,
-- Fast Food, Fehlimporte). Über die Suche bleibt er auffindbar.
alter table public.spots add column if not exists hidden boolean not null default false;
-- profiles.figure: gezeichnete Figur auf der Karte (Farbe/Form 0–7), Kopf = Profilbild.
alter table public.profiles add column if not exists figure smallint not null default 0
  check (figure between 0 and 7);
