// Demo-Inhalte für München. Orte stammen aus öffentlichen Empfehlungslisten
// (Mit Vergnügen, Mr. München, in-muenchen, Isarblog u. a.), Texte sind eigene.

export const BOTS = [
  { username: "lena.brunch", name: "Lena", bio: "Sonntags immer irgendwo beim Brunch. Glockenbach-Kind.", interests: ["Brunch", "Kaffee", "Flohmärkte"], creator: true },
  { username: "jonas.isar", name: "Jonas", bio: "Rad, Isar, Biergarten. In der Reihenfolge.", interests: ["Draußen", "Sport", "Biergarten"] },
  { username: "mira.eats", name: "Mira", bio: "Sammle Lieblingsrestaurants wie andere Postkarten.", interests: ["Essen", "Wein", "Neueröffnungen"], creator: true },
  { username: "tom.nachts", name: "Tom", bio: "Bartender a. D. Ich weiß, wo der erste Drink gut ist.", interests: ["Bars", "Musik", "Cocktails"], creator: true },
  { username: "aylin.kaffee", name: "Aylin", bio: "Flat White Expertin. Croissant-Kritikerin.", interests: ["Kaffee", "Gebäck", "Lesen"] },
  { username: "felix.dach", name: "Felix", bio: "Immer auf der Suche nach dem besten Blick über die Stadt.", interests: ["Rooftops", "Sonnenuntergang", "Fotos"], creator: true },
  { username: "sophie.west", name: "Sophie", bio: "Westend, Westpark, Weißwein.", interests: ["Parks", "Wein", "Yoga"] },
  { username: "david.neu", name: "David", bio: "Neu in München und probiere alles aus.", interests: ["Neueröffnungen", "Essen", "Leute kennenlernen"] },
  { username: "nina.markt", name: "Nina", bio: "Markt am Samstag ist mein Ritual.", interests: ["Märkte", "Kochen", "Kaffee"] },
  { username: "ben.surf", name: "Ben", bio: "Eisbach im Winter? Klar.", interests: ["Surfen", "Draußen", "Sport"] },
  { username: "clara.kultur", name: "Clara", bio: "Museum am Vormittag, Bar am Abend.", interests: ["Kultur", "Bars", "Kunst"] },
  { username: "max.schwabing", name: "Max", bio: "Schwabing seit 30 Jahren. Kenne jede Ecke.", interests: ["Klassiker", "Biergarten", "Kaffee"] },
];

type ListDef = { owner: string; title: string; emoji: string; description: string; places: { name: string; note: string }[] };

export const LISTS: ListDef[] = [
  { owner: "lena.brunch", title: "Brunch, der sich lohnt", emoji: "🥞", description: "Wo sich das Anstehen am Wochenende wirklich lohnt.", places: [
    { name: "LYFE", note: "Pflanzlich und trotzdem richtig satt." },
    { name: "Délice La Brasserie", note: "Französisch, mit Eggs Benedict zum Niederknien." },
    { name: "Bellevue di Monaco", note: "Guter Kaffee für eine gute Sache." },
    { name: "Emmi's Kitchen", note: "Früh kommen, es wird voll." },
    { name: "Café Kosmos", note: "Chillig, günstig, Hauptbahnhof-nah." },
    { name: "Ohana Tagescafé", note: "Bowls und Sonne auf der Terrasse." },
    { name: "Café Dankl", note: "Klein, gemütlich, Haidhausen." },
  ]},
  { owner: "david.neu", title: "Neu in München", emoji: "✨", description: "Frisch eröffnet und schon Gesprächsthema.", places: [
    { name: "Orfanos Croissanterie", note: "Croissants, für die Leute Schlange stehen." },
    { name: "Florentine Tagesbar", note: "Morgens Kaffee, abends Wein." },
    { name: "Herr Bartels", note: "Neue Bar mit sehr guten Drinks." },
    { name: "SPIN Bar München", note: "Ping-Pong und Drinks, gut für Gruppen." },
    { name: "Casele München", note: "Italienisch, gemütlich, neu." },
  ]},
  { owner: "felix.dach", title: "Über den Dächern", emoji: "🌇", description: "Rooftops und Terrassen für den Sonnenuntergang.", places: [
    { name: "Fitzroy Rooftop", note: "Bester Blick auf die Frauenkirche." },
    { name: "Frau im Mond", note: "Terrasse mitten in der Stadt." },
    { name: "The LOUIS Roof Terrace", note: "Schick, mit Blick auf den Viktualienmarkt." },
    { name: "Deutsche Eiche Dachterrasse", note: "Entspannt, Glockenbach-Vibes." },
    { name: "Café Vorhoelzer Forum", note: "Geheimtipp auf dem TU-Dach." },
    { name: "Olympiaberg", note: "Gratis-Rooftop für Picknick." },
  ]},
  { owner: "tom.nachts", title: "Bars für den ersten Drink", emoji: "🍸", description: "Gut für den Start in den Abend, ohne Reservierung.", places: [
    { name: "Zephyr Bar", note: "Kreative Drinks, kleine Bar." },
    { name: "Bird Bar", note: "Gemütlich, gute Musik." },
    { name: "The Tailor", note: "Klassiker, perfekt gemixt." },
    { name: "Alte Utting", note: "Ein Schiff auf einer Brücke. Muss man gesehen haben." },
    { name: "Flushing Meadows", note: "Rooftop-Bar im Glockenbach." },
    { name: "Call Soul", note: "Soul, Funk und lange Nächte." },
  ]},
  { owner: "aylin.kaffee", title: "Bester Kaffee & Gebäck", emoji: "☕", description: "Für den Kaffee, der den Tag rettet.", places: [
    { name: "Patisserie Siessl", note: "Törtchen wie in Paris." },
    { name: "Café Bicicletta", note: "Espresso im Stehen, italienisch." },
    { name: "Mary's Coffee Club", note: "Vintage-Tassen, selbst gebackene Kuchen." },
    { name: "Café Frischhut", note: "Schmalznudeln seit Generationen." },
    { name: "Man vs Machine Coffee", note: "Specialty Coffee, sehr gute Bohnen." },
    { name: "Pâtisserie Isabella", note: "Tartes, für die man zurückkommt." },
  ]},
  { owner: "mira.eats", title: "Abendessen mit Freunden", emoji: "🍝", description: "Zum Teilen, Lachen, lange Sitzenbleiben.", places: [
    { name: "NENI München", note: "Teilen ist hier Pflicht." },
    { name: "Levante Glockenbach", note: "Mezze bis zum Umfallen." },
    { name: "Cooperativa", note: "Italienisch, laut und herzlich." },
    { name: "Brasserie Colette Tim Raue", note: "Französische Klassiker." },
    { name: "Giorgia Trattoria", note: "Pasta wie bei der Nonna." },
    { name: "Soul Kitchen München", note: "Gutes Essen, gute Stimmung." },
  ]},
  { owner: "jonas.isar", title: "Draußen in der Stadt", emoji: "🌳", description: "Die Klassiker, wenn die Sonne rauskommt.", places: [
    { name: "Eisbachwelle", note: "Den Surfern zuschauen, auch im Winter." },
    { name: "Chinesischer Turm", note: "Biergarten-Klassiker im Englischen Garten." },
    { name: "Flaucher", note: "Grillen und Baden an der Isar." },
    { name: "Viktualienmarkt", note: "Samstags Brotzeit holen." },
    { name: "Augustiner-Keller", note: "Kastanien, Maß, perfekt." },
    { name: "Westpark", note: "Ruhiger als der Englische Garten." },
    { name: "Hirschgarten", note: "Mit Hirschen. Wirklich." },
  ]},
];

export const PLACES = [...new Set(LISTS.flatMap((l) => l.places.map((p) => p.name)))];

export const QUOTES = [
  "Mein Lieblingsplatz für den Sonntag.",
  "Unbedingt den Kaffee probieren.",
  "Am besten unter der Woche, dann ist es ruhiger.",
  "Hier bringe ich jeden Besuch hin.",
  "War skeptisch, jetzt bin ich Stammgast.",
  "Perfekt für ein erstes Date.",
  "Personal ist super herzlich.",
  "Bei Sonne der beste Ort der Stadt.",
];

export const CAPTIONS: Record<string, string[]> = {
  cafe: ["Erster Kaffee des Tages ☕", "Croissant-Alarm 🥐", "Gerade richtig gemütlich hier", "Noch zwei Plätze am Fenster frei", "Brunch-Schlange heute kurz!"],
  food: ["Heute volles Haus 🍝", "Das hier teilen wir nicht", "Tisch für vier, Stimmung top", "Tagesspecial ist der Wahnsinn"],
  bar: ["Erster Drink, los geht's 🍸", "Musik ist heute richtig gut", "Happy Hour läuft noch", "Wer kommt noch vorbei?"],
  nightlife: ["Tanzfläche füllt sich 🎶", "Heute lohnt es sich", "DJ ist on fire"],
  outdoor: ["Sonne tanken ☀️", "Hier ist gerade richtig was los", "Perfektes Licht gerade", "Picknick-Wetter!", "Spaziergang mit Aussicht"],
  culture: ["Neue Ausstellung lohnt sich", "Ruhig und schön hier", "Kunst am Vormittag"],
  other: ["Gerade hier 👋", "Schöner Moment", "Komm vorbei!"],
};
