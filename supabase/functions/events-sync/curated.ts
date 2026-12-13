// dale-Tipps: große Events in München, von dale kuratiert (Liste mit Belal abgestimmt, 13.12.2026).
// Nur Fakten (Titel, Ort, Datum). Uhrzeit nur, wo sie feststeht; sonst zeigt die App nur das Datum.
// hours = Öffnungszeiten je ISO-Wochentag (1 = Mo) für mehrtägige Feste.

export type Venue = { q: string; lat: number; lng: number };
export type Hours = { d: number[]; from: string; to: string }[];
export type Curated = {
  id: string; title: string; venue: keyof typeof VENUES;
  date: string;            // erster Tag, JJJJ-MM-TT
  until?: string;          // letzter Tag bei mehrtägigen Events
  time?: string;           // Beginn HH:MM, wenn bekannt
  hours?: Hours;
  category: "konzert" | "sport" | "fest" | "markt" | "party" | "kultur" | "sonstiges";
  url?: string; note?: string;
};

export const VENUES = {
  olympiahalle: { q: "Olympiahalle München, Spiridon-Louis-Ring 21", lat: 48.1752, lng: 11.5518 },
  sapgarden: { q: "SAP Garden, Toni-Merkens-Weg 4, München", lat: 48.1772, lng: 11.5468 },
  allianz: { q: "Allianz Arena, Werner-Heisenberg-Allee 25, München", lat: 48.2188, lng: 11.6247 },
  theresienwiese: { q: "Theresienwiese, München", lat: 48.1316, lng: 11.5497 },
  koenigsplatz: { q: "Königsplatz, München", lat: 48.1458, lng: 11.5655 },
  tollwood: { q: "Tollwood Sommerfestival, Olympiapark Süd, München", lat: 48.1690, lng: 11.5480 },
  iphitos: { q: "MTTC Iphitos, Aumeisterweg 10, München", lat: 48.1766, lng: 11.6100 },
  mariahilfplatz: { q: "Mariahilfplatz, München", lat: 48.1282, lng: 11.5837 },
  leopoldstrasse: { q: "Leopoldstraße, München", lat: 48.1590, lng: 11.5856 },
  marienplatz: { q: "Marienplatz, München", lat: 48.1374, lng: 11.5755 },
  viktualienmarkt: { q: "Viktualienmarkt, München", lat: 48.1351, lng: 11.5763 },
  nockherberg: { q: "Paulaner am Nockherberg, Hochstraße 77, München", lat: 48.1229, lng: 11.5803 },
  loewenbraeu: { q: "Löwenbräukeller, Nymphenburger Straße 2, München", lat: 48.1475, lng: 11.5622 },
  augustinerkeller: { q: "Augustiner-Keller, Arnulfstraße 52, München", lat: 48.1437, lng: 11.5490 },
  giesinger: { q: "Giesinger Bräu, Martin-Luther-Straße 2, München", lat: 48.1131, lng: 11.5795 },
  riem: { q: "Galopprennbahn München-Riem", lat: 48.1353, lng: 11.6930 },
  reitanlage: { q: "Olympia-Reitanlage München-Riem", lat: 48.1300, lng: 11.7000 },
  kunstareal: { q: "Pinakothek der Moderne, München", lat: 48.1473, lng: 11.5720 },
  garchingersee: { q: "Garchinger See", lat: 48.2420, lng: 11.6330 },
  beachresort: { q: "Beach Resort München, Oberschleißheim", lat: 48.2450, lng: 11.5450 },
  neuraum: { q: "Neuraum Club, Arnulfstraße 17, München", lat: 48.1430, lng: 11.5570 },
  muffatwerk: { q: "Muffatwerk, Zellstraße 4, München", lat: 48.1330, lng: 11.5880 },
  p1: { q: "P1 Club, Prinzregentenstraße 1, München", lat: 48.1440, lng: 11.5860 },
  backstage: { q: "Backstage München, Reitknechtstraße 6", lat: 48.1440, lng: 11.5210 },
  bergson: { q: "Bergson Kunstkraftwerk, Bergsonstraße 117, München", lat: 48.1560, lng: 11.4200 },
  milla: { q: "Milla Club, Holzstraße 28, München", lat: 48.1290, lng: 11.5680 },
} satisfies Record<string, Venue>;

const OLY = "https://www.olympiapark.de";
const ARENA = "https://allianz-arena.com";
const TW = "https://www.tollwood.de";
const DULT = "https://www.auerdult.de";
const ALL = [1, 2, 3, 4, 5, 6, 7];

const concert = (id: string, title: string, venue: Curated["venue"], date: string, url?: string): Curated =>
  ({ id, title, venue, date, category: "konzert", url });

export const CURATED: Curated[] = [
  // Silvester 2026
  { id: "silvester26-tollwood", title: "Tollwood Silvesterparty", venue: "theresienwiese", date: "2026-12-31", category: "party", url: TW },
  { id: "silvester26-neuraum", title: "Silvester im Neuraum", venue: "neuraum", date: "2026-12-31", category: "party" },
  { id: "silvester26-muffatwerk", title: "Silvester im Muffatwerk", venue: "muffatwerk", date: "2026-12-31", category: "party" },
  { id: "silvester26-p1", title: "Silvester im P1", venue: "p1", date: "2026-12-31", category: "party" },
  { id: "silvester26-backstage", title: "Silvester im Backstage", venue: "backstage", date: "2026-12-31", category: "party" },
  { id: "silvester26-bergson", title: "Silvester im Bergson Kunstkraftwerk", venue: "bergson", date: "2026-12-31", category: "party" },
  { id: "silvester26-milla", title: "Silvester im Milla", venue: "milla", date: "2026-12-31", category: "party" },

  // Januar
  { id: "handball-wm-tun", title: "Handball-WM: Deutschland – Tunesien", venue: "sapgarden", date: "2027-01-13", category: "sport" },
  { id: "handball-wm-uru", title: "Handball-WM: Deutschland – Uruguay", venue: "sapgarden", date: "2027-01-15", category: "sport" },
  { id: "handball-wm-srb", title: "Handball-WM: Deutschland – Serbien", venue: "sapgarden", date: "2027-01-17", category: "sport" },
  concert("fanta4-1", "Die Fantastischen Vier", "olympiahalle", "2027-01-17", OLY),
  concert("fanta4-2", "Die Fantastischen Vier", "olympiahalle", "2027-01-18", OLY),

  // Februar
  concert("ffdp", "Five Finger Death Punch", "olympiahalle", "2027-02-02", OLY),
  { id: "muenchen-narrisch", title: "Straßenfasching „München narrisch“", venue: "marienplatz", date: "2027-02-07", until: "2027-02-09", category: "fest" },
  { id: "tanz-marktfrauen", title: "Tanz der Marktfrauen", venue: "viktualienmarkt", date: "2027-02-09", category: "fest" },
  { id: "starkbier-giesing", title: "Giesinger Starkbierfest", venue: "giesinger", date: "2027-02-11", until: "2027-03-07", category: "fest", note: "Termin noch vorläufig." },
  { id: "starkbier-loewenbraeu", title: "Löwenbräu Starkbierfest", venue: "loewenbraeu", date: "2027-02-12", until: "2027-03-20", category: "fest" },
  { id: "starkbier-augustiner", title: "Starkbierfest im Augustiner-Keller", venue: "augustinerkeller", date: "2027-02-19", until: "2027-03-27", category: "fest", note: "Termin noch vorläufig." },
  concert("rush", "Rush", "olympiahalle", "2027-02-25", OLY),
  concert("james-blunt", "James Blunt", "olympiahalle", "2027-02-26", OLY),
  { id: "starkbier-nockherberg", title: "Starkbierfest am Nockherberg", venue: "nockherberg", date: "2027-02-26", until: "2027-03-21", category: "fest" },

  // März
  { id: "st-patricks", title: "St. Patrick's Day", venue: "leopoldstrasse", date: "2027-03-13", until: "2027-03-14", category: "fest" },

  // April
  concert("olivia-rodrigo-1", "Olivia Rodrigo", "olympiahalle", "2027-04-01", OLY),
  concert("olivia-rodrigo-2", "Olivia Rodrigo", "olympiahalle", "2027-04-02", OLY),
  concert("kool-gang", "Kool & the Gang", "olympiahalle", "2027-04-03", OLY),
  { id: "bmw-open", title: "BMW Open (Tennis)", venue: "iphitos", date: "2027-04-10", until: "2027-04-18", category: "sport" },
  concert("30stm", "Thirty Seconds to Mars", "olympiahalle", "2027-04-12", OLY),
  { id: "fruehlingsfest", title: "Frühlingsfest", venue: "theresienwiese", date: "2027-04-16", until: "2027-05-02", category: "fest", note: "Termin noch vorläufig." },
  concert("lea", "LEA", "olympiahalle", "2027-04-17", OLY),
  concert("simple-minds", "Simple Minds", "olympiahalle", "2027-04-20", OLY),
  concert("maffay-oerding", "Peter Maffay + Johannes Oerding", "olympiahalle", "2027-04-21", OLY),
  { id: "maidult", title: "Auer Maidult", venue: "mariahilfplatz", date: "2027-04-24", until: "2027-05-02", category: "markt", url: DULT, hours: [{ d: ALL, from: "10:00", to: "20:00" }] },
  concert("aerzte-1", "Die Ärzte", "olympiahalle", "2027-04-26", OLY),
  concert("aerzte-2", "Die Ärzte", "olympiahalle", "2027-04-27", OLY),

  // Mai
  { id: "corso-leopold-mai", title: "Corso Leopold", venue: "leopoldstrasse", date: "2027-05-08", until: "2027-05-09", category: "fest" },
  concert("greta-van-fleet", "Greta Van Fleet", "olympiahalle", "2027-05-15", OLY),
  { id: "isle-opening", title: "Isle of Summer Opening", venue: "riem", date: "2027-05-15", category: "party", url: "https://www.isleofsummer.de" },
  concert("scorpions", "Scorpions", "olympiahalle", "2027-05-22", OLY),
  concert("sombr", "Sombr", "olympiahalle", "2027-05-28", OLY),
  concert("groenemeyer-1", "Herbert Grönemeyer", "olympiahalle", "2027-05-29", OLY),
  concert("groenemeyer-2", "Herbert Grönemeyer", "olympiahalle", "2027-05-30", OLY),

  // Juni
  concert("jlo", "Jennifer Lopez", "olympiahalle", "2027-06-06", OLY),
  concert("smashing-pumpkins", "The Smashing Pumpkins", "olympiahalle", "2027-06-08", OLY),
  { id: "isle-festival", title: "Isle of Summer Festival", venue: "reitanlage", date: "2027-06-12", category: "party", url: "https://www.isleofsummer.de" },
  { id: "stadtgruendungsfest", title: "Stadtgründungsfest", venue: "marienplatz", date: "2027-06-12", until: "2027-06-13", category: "fest" },
  concert("motley-crue", "Mötley Crüe", "olympiahalle", "2027-06-15", OLY),
  concert("bon-jovi-1", "Bon Jovi", "allianz", "2027-06-16", ARENA),
  concert("bon-jovi-2", "Bon Jovi", "allianz", "2027-06-18", ARENA),
  { id: "tollwood-sommer", title: "Tollwood Sommerfestival", venue: "tollwood", date: "2027-06-18", until: "2027-07-18", category: "fest", url: TW, note: "Termin noch vorläufig." },
  concert("tw-alice-cooper", "Alice Cooper (Tollwood)", "tollwood", "2027-06-18", TW),
  concert("nickelback", "Nickelback", "olympiahalle", "2027-06-19", OLY),
  concert("tw-kool-savas", "Kool Savas (Tollwood)", "tollwood", "2027-06-19", TW),
  { id: "anyma-1", title: "Anyma", venue: "koenigsplatz", date: "2027-06-19", category: "party" },
  { id: "anyma-2", title: "Anyma", venue: "koenigsplatz", date: "2027-06-20", category: "party" },
  concert("rod-stewart", "Rod Stewart", "olympiahalle", "2027-06-20", OLY),
  concert("tw-marteria", "Marteria (Tollwood)", "tollwood", "2027-06-21", TW),
  concert("tw-jack-johnson", "Jack Johnson (Tollwood)", "tollwood", "2027-06-23", TW),
  concert("tw-freundeskreis", "Freundeskreis (Tollwood)", "tollwood", "2027-06-26", TW),
  concert("tw-simply-red", "Simply Red (Tollwood)", "tollwood", "2027-06-27", TW),
  concert("tw-qotsa", "Queens of the Stone Age (Tollwood)", "tollwood", "2027-06-28", TW),
  concert("tw-mark-forster", "Mark Forster (Tollwood)", "tollwood", "2027-06-29", TW),

  // Juli
  concert("tw-danger-dan", "Danger Dan (Tollwood)", "tollwood", "2027-07-01", TW),
  concert("oasis-1", "Oasis", "allianz", "2027-07-02", ARENA),
  { id: "kunstareal-fest", title: "Kunstareal-Fest", venue: "kunstareal", date: "2027-07-02", until: "2027-07-04", category: "kultur" },
  concert("oasis-2", "Oasis", "allianz", "2027-07-03", ARENA),
  concert("oasis-3", "Oasis", "allianz", "2027-07-06", ARENA),
  concert("tw-pogues", "The Pogues (Tollwood)", "tollwood", "2027-07-08", TW),
  concert("tw-sarah-connor", "Sarah Connor (Tollwood)", "tollwood", "2027-07-09", TW),
  concert("bruno-mars-1", "Bruno Mars", "allianz", "2027-07-11", ARENA),
  concert("tw-amy-macdonald", "Amy Macdonald (Tollwood)", "tollwood", "2027-07-13", TW),
  concert("bruno-mars-2", "Bruno Mars", "allianz", "2027-07-13", ARENA),
  concert("bruno-mars-3", "Bruno Mars", "allianz", "2027-07-14", ARENA),
  concert("tw-wanda-1", "Wanda (Tollwood)", "tollwood", "2027-07-15", TW),
  concert("tw-wanda-2", "Wanda (Tollwood)", "tollwood", "2027-07-16", TW),
  concert("tw-meute", "Meute (Tollwood)", "tollwood", "2027-07-17", TW),
  concert("stray-kids-1", "Stray Kids", "allianz", "2027-07-17", ARENA),
  concert("stray-kids-2", "Stray Kids", "allianz", "2027-07-18", ARENA),
  { id: "schall-im-schilf", title: "Schall im Schilf", venue: "garchingersee", date: "2027-07-17", category: "party" },
  { id: "jakobidult", title: "Auer Jakobidult", venue: "mariahilfplatz", date: "2027-07-24", until: "2027-08-01", category: "markt", url: DULT, hours: [{ d: ALL, from: "10:00", to: "20:00" }] },
  concert("bsb-1", "Backstreet Boys", "allianz", "2027-07-30", ARENA),
  concert("bsb-2", "Backstreet Boys", "allianz", "2027-07-31", ARENA),

  // August
  { id: "isle-beach", title: "Isle of Summer Beach", venue: "beachresort", date: "2027-08-07", category: "party", url: "https://www.isleofsummer.de" },
  concert("kraftklub-1", "Kraftklub", "koenigsplatz", "2027-08-13"),
  concert("kraftklub-2", "Kraftklub", "koenigsplatz", "2027-08-14"),

  // September
  { id: "corso-leopold-sep", title: "Corso Leopold", venue: "leopoldstrasse", date: "2027-09-11", until: "2027-09-12", category: "fest" },
  concert("ronan-keating", "Ronan Keating", "olympiahalle", "2027-09-17", OLY),
  {
    id: "oktoberfest-2027", title: "Oktoberfest", venue: "theresienwiese", date: "2027-09-18", until: "2027-10-03", category: "fest",
    url: "https://www.oktoberfest.de",
    hours: [{ d: [1, 2, 3, 4, 5], from: "10:00", to: "23:30" }, { d: [6, 7], from: "09:00", to: "23:30" }],
  },

  // Oktober
  concert("sido", "Sido", "olympiahalle", "2027-10-02", OLY),
  { id: "kirchweihdult", title: "Auer Kirchweihdult", venue: "mariahilfplatz", date: "2027-10-16", until: "2027-10-24", category: "markt", url: DULT, hours: [{ d: ALL, from: "10:00", to: "20:00" }] },
];
