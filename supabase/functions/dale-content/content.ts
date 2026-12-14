// Start-Inhalte vom Konto "dale" (Belal 14.12.2026: "ja finde ich gut" zum Doc
// "dale: Gruppen und Listen zum Start", alle mit ★). Erst Probelauf, eingespielt wird nur auf Belals Wort.

export type Place = { q: string; note: string; name: string };
export type CList = {
  title: string; emoji: string; description: string;
  fresh?: boolean;     // neue Orte: 50 statt 150 Bewertungen reichen
  region?: boolean;    // Orte dürfen außerhalb Münchens liegen (Seen, Berge)
  expires?: string;
  places: Place[];
};
const P = (name: string, note: string, q?: string): Place => ({ name, note, q: q ?? name });

export const LISTS: CList[] = [
  // ── Tagespläne: Notiz beginnt mit Uhrzeit, Reihenfolge = Ablauf ──
  { title: "Perfekter Sonntag in Haidhausen", emoji: "☀️", description: "Ein ganzer Sonntag zu Fuß: Frühstück, Isar, Schwimmen, Abendessen.", places: [
    P("Café Voila", "10:00 · Frühstück im Altbau, am Wochenende früh da sein.", "Café Voila Wörthstraße 5 München"),
    P("Maximiliansanlagen", "12:00 · Spaziergang am Isarhang bis zum Friedensengel.", "Maximiliansanlagen München"),
    P("Friedensengel", "13:00 · Kurz auf die Stufen setzen und über die Stadt schauen.", "Friedensengel München"),
    P("Müller'sches Volksbad", "16:00 · Schwimmen oder Sauna im Jugendstilbad.", "Müller'sches Volksbad Rosenheimer Straße 1"),
    P("Wirtshaus in der Au", "18:30 · Bayerisch zum Abschluss, bekannt für Knödel.", "Wirtshaus in der Au Lilienstraße 51"),
  ]},
  { title: "Regentag ohne Langeweile", emoji: "🌧️", description: "Wenn es draußen grau ist: ein Tag fast nur drinnen.", places: [
    P("Deutsches Museum", "10:30 · Zwei, drei Stunden reichen. Nicht alles sehen wollen.", "Deutsches Museum Museumsinsel 1"),
    P("Café Frischhut", "13:30 · Schmalznudeln, frisch aus dem Fett.", "Café Frischhut Prälat-Zistl-Straße 8"),
    P("Museum Brandhorst", "15:00 · Moderne Kunst, gut in einer Stunde.", "Museum Brandhorst Theresienstraße 35a"),
    P("Museum Lichtspiele", "17:30 · Kleines Kino mit Charme, viele Filme im Original.", "Museum Lichtspiele Lilienstraße 2"),
    P("Schneider Bräuhaus", "20:00 · Warm essen im Tal, Weißbier dazu.", "Schneider Bräuhaus Tal 7"),
  ]},
  { title: "Erstes Wochenende in München", emoji: "🧳", description: "Die Klassiker an einem Wochenende, ohne Touristenfallen.", places: [
    P("Viktualienmarkt", "Samstag 10:00 · Durch die Stände, Kaffee to go, Brezn.", "Viktualienmarkt München"),
    P("Alter Peter", "11:30 · Die Treppen hoch, oben der beste Blick über die Altstadt.", "Kirche St. Peter München Rindermarkt 1"),
    P("Eisbachwelle", "13:00 · Den Surfern zuschauen, dann in den Englischen Garten.", "Eisbachwelle München"),
    P("Chinesischer Turm", "14:30 · Biergarten mitten im Englischen Garten.", "Chinesischer Turm Englischer Garten"),
    P("Augustiner-Keller", "Samstag 19:00 · Großer Biergarten und Keller, gut für Gruppen.", "Augustiner-Keller Arnulfstraße 52"),
    P("Olympiapark", "Sonntag · Auf den Olympiaberg, bei Föhn sieht man die Alpen.", "Olympiapark München"),
  ]},
  { title: "Sommerabend an der Isar", emoji: "🌅", description: "Nach der Arbeit raus ans Wasser, bis es dunkel wird.", places: [
    P("Kiosk an der Reichenbachbrücke", "18:00 · Getränke holen, wie alle anderen auch.", "Kiosk an der Reichenbachbrücke München"),
    P("Flaucher", "18:30 · Kiesbänke, Füße ins Wasser, Sonnenuntergang.", "Flaucher Isar München"),
    P("Biergarten am Flaucher", "20:00 · Etwas essen, wenn der Hunger kommt.", "Zum Flaucher Isarauen 8"),
    P("Zephyr Bar", "22:00 · Noch ein Drink in einer kleinen Bar mit ausgezeichneten Cocktails.", "Zephyr Bar Baaderstraße 68"),
  ]},
  { title: "Date ohne Druck", emoji: "💬", description: "Kurz anfangen, verlängern, wenn es passt.", places: [
    P("Man versus Machine", "Start · Ein Kaffee. Wenn es nicht passt, ist man nach 20 Minuten raus.", "Man versus Machine Müllerstraße 23"),
    P("Museum Brandhorst", "Weiter · Kunst gibt Gesprächsstoff.", "Museum Brandhorst Theresienstraße 35a"),
    P("Grapes Weinbar", "Abend · Ein Glas Wein in der Altstadt.", "Grapes Weinbar Ledererstraße 8a"),
    P("Englischer Garten", "Zum Schluss · Ein Spaziergang, wenn noch keiner gehen will.", "Englischer Garten München"),
  ]},

  // ── Viertel ──
  { title: "Sendling & Westend", emoji: "🏡", description: "Wenig Touristen, viel Viertel. Zwischen Westpark und Schlachthof.", places: [
    P("Westpark", "Seen, Rosengarten und viel Platz zum Liegen.", "Westpark München"),
    P("Augustiner Bräustuben", "Wirtshaus direkt an der Brauerei.", "Augustiner Bräustuben Landsberger Straße 19"),
    P("Bahnwärter Thiel", "Kulturort aus alten Waggons und Containern.", "Bahnwärter Thiel Tumblingerstraße 29"),
    P("Wirtshaus im Schlachthof", "Kabarett, Konzerte und Wirtshausküche.", "Wirtshaus im Schlachthof Zenettistraße 9"),
    P("Gasteig HP8", "Kultur in der alten Trafohalle, mit Café.", "Gasteig HP8 Hans-Preißinger-Straße 8"),
    P("Stragula", "Kleine Bar im Westend.", "Stragula Bergmannstraße 66"),
    P("Café Marais", "Café und kleiner Laden in einem.", "Café Marais Parkstraße 2"),
  ]},
  { title: "Giesing", emoji: "⚽", description: "Stadion, eigene Brauerei und ehrliche Kneipen.", places: [
    P("Giesinger Bräu", "Die Brauerei vom Viertel, mit Wirtschaft.", "Giesinger Bräu Martin-Luther-Straße 2"),
    P("Paulaner am Nockherberg", "Biergarten und Festsaal, bekannt vom Starkbieranstich.", "Paulaner am Nockherberg Hochstraße 77"),
    P("Grünwalder Stadion", "Kult-Stadion, auch für Nicht-Fans ein Erlebnis.", "Grünwalder Stadion München"),
    P("Heilig-Kreuz-Kirche", "Kirche am Hang, schöner Blick über die Stadt.", "Heilig-Kreuz-Kirche Giesing München"),
    P("Giesinger Bahnhof", "Kulturbahnhof mit Programm und Wirtschaft.", "Giesinger Bahnhof Kulturzentrum München"),
    P("Weißenseepark", "Kleiner See, Wiese und Ruhe.", "Weißenseepark München"),
  ]},

  // ── Kategorien ──
  { title: "Günstig und richtig gut essen", emoji: "💸", description: "Satt und glücklich, meist unter 15 Euro.", places: [
    P("Bergwolf", "Currywurst und Pommes, bis spät.", "Bergwolf Fraunhoferstraße 17"),
    P("Ruff's Burger", "Burger, die viele für die besten der Stadt halten.", "Ruff's Burger München"),
    P("Takumi", "Japanische Ramen, schnell und gut.", "Takumi Ramen München"),
    P("Café Ignaz", "Vegetarisch, günstig, seit Jahrzehnten.", "Café Ignaz Georgenstraße 67"),
    P("Gaststätte Großmarkthalle", "Weißwurst, wie sie sein soll.", "Gaststätte Großmarkthalle Kochelseestraße 13"),
    P("60 seconds to napoli", "Neapolitanische Pizza, schnell und günstig.", "60 seconds to napoli Sendlinger Straße 12"),
  ]},
  { title: "Pizza, Pasta, Ramen", emoji: "🍜", description: "Die Lieblinge für jeden Abend.", places: [
    P("Il Mulino", "Italienischer Klassiker mit großem Garten.", "Il Mulino Görresstraße 1"),
    P("60 seconds to napoli", "Neapolitanische Pizza, der Teig ist das Beste daran.", "60 seconds to napoli Sendlinger Straße 12"),
    P("Ca'D'oro", "Italiener am Hauptbahnhof, Pizza und Pasta.", "Ca'D'oro Bayerstraße 31"),
    P("Takumi", "Kräftige Brühe, dicke Nudeln.", "Takumi Ramen Heßstraße 71"),
    P("Hako Ramen", "Japanische Nudelbar am Oberanger, oft voll.", "Hako Ramen Oberanger 28"),
  ]},
  { title: "Vegetarisch und vegan, ohne Verzicht", emoji: "🌱", description: "Für alle am Tisch, auch für die, die sonst Fleisch essen.", places: [
    P("Max Pett", "Komplett vegan, mitten in der Stadt.", "Max Pett Pettenkoferstraße 8"),
    P("Prinz Myshkin", "Vegetarisch, seit Jahrzehnten eine Institution.", "Prinz Myshkin Hackenstraße 2"),
    P("Bodhi", "Vegan im Westend, auch Brunch.", "Bodhi Ligsalzstraße 23"),
    P("Siggis", "Vegane Burger und Bowls.", "SIGGIS vegan burger Augustenstraße 4"),
    P("Café Ignaz", "Vegetarisches Buffet, günstig.", "Café Ignaz Georgenstraße 67"),
    P("Emmi's Kitchen", "Vegan im Glockenbach, auch zum Brunch.", "Emmi's Kitchen Buttermelcherstraße 11"),
  ]},
  { title: "Weinbars zum Hängenbleiben", emoji: "🍷", description: "Klein, gemütlich, gute Gläser.", places: [
    P("Weinhaus Neuner", "Eins der ältesten Weinhäuser der Stadt.", "Weinhaus Neuner Herzogspitalstraße 8"),
    P("Vinaiolo", "Italienisch in Haidhausen, große Weinkarte.", "Vinaiolo Steinstraße 42"),
    P("Rumpler", "Gemütlich im Glockenbach, gute Weine zu bayerischer Küche.", "Rumpler Baumstraße 21"),
    P("Grapes Weinbar", "Kleine Weinbar in der Altstadt.", "Grapes Weinbar Ledererstraße 8a"),
  ]},
  { title: "Biergärten, die nicht jeder kennt", emoji: "🍺", description: "Abseits der großen Touristenplätze.", places: [
    P("Taxisgarten", "Ruhiger Biergarten in Gern, bekannt für Steckerlfisch.", "Taxisgarten Taxisstraße 12"),
    P("Michaeligarten", "Am See im Ostpark.", "Michaeligarten Feichtstraße 10"),
    P("Hirschau", "Im Norden vom Englischen Garten, mit Spielplatz.", "Hirschau Biergarten Gyßlingstraße 15"),
    P("Aumeister", "Am Ende vom Englischen Garten, mit dem Rad perfekt.", "Aumeister Sondermeierstraße 1"),
    P("Max-Emanuel-Brauerei", "Kleiner Biergarten in der Maxvorstadt.", "Max-Emanuel-Brauerei Adalbertstraße 33"),
    P("Menterschwaige", "Großer Garten über dem Isartal.", "Menterschwaige Menterschwaigstraße 4"),
  ]},
  { title: "Rooftops & Aussicht", emoji: "🏙️", description: "Drinks und Blick über die Stadt.", places: [
    P("Frau im Mond", "Dachterrasse auf dem Deutschen Museum, mit Drinks.", "Frau im Mond Dachterrasse Deutsches Museum"),
    P("Alter Peter", "Rund 300 Stufen, oben der beste Blick auf die Altstadt.", "Turm Alter Peter Petersplatz 1"),
    P("Monopteros", "Kleiner Tempel auf dem Hügel, Blick auf die Türme der Stadt.", "Monopteros Englischer Garten"),
    P("Olympiaberg", "Abends hoch, bei Föhn sieht man die Alpen.", "Olympiapark München"),
    P("Friedensengel", "Auf den Stufen sitzen, unten die Isar.", "Friedensengel München"),
  ]},

  // ── Aktiv und draußen ──
  { title: "Seen mit der S-Bahn", emoji: "🏊", region: true, description: "Baden ohne Auto, alles mit S-Bahn oder Rad erreichbar.", places: [
    P("Starnberger See", "S6 bis Starnberg, Ufer direkt am Bahnhof.", "Starnberger See Seepromenade Starnberg"),
    P("Ammersee", "S8 bis Herrsching, dann am Ufer entlang.", "Ammersee Herrsching Seepromenade"),
    P("Wörthsee", "S8 bis Steinebach, kleiner und wärmer.", "Wörthsee Strandbad"),
    P("Pilsensee", "S8 bis Seefeld-Hechendorf, ruhig.", "Pilsensee Seefeld"),
    P("Feringasee", "Mit dem Rad aus der Stadt, Badesee im Nordosten.", "Feringasee Unterföhring"),
    P("Langwieder See", "S3 bis Langwied, Badesee im Westen.", "Langwieder See München"),
  ]},
  { title: "Laufstrecken mit Aussicht", emoji: "🏃", description: "Runden für Anfänger und für lange Läufe.", places: [
    P("Englischer Garten", "Große Runde um den Kleinhesseloher See, rund 5 km.", "Englischer Garten München"),
    P("Isarauen am Flaucher", "Flach am Wasser entlang, so lang du willst.", "Flaucher Isar München"),
    P("Olympiapark", "Mit Berg, für alle, die Höhenmeter mögen.", "Olympiapark München"),
    P("Nymphenburger Schlosspark", "Kieswege, Kanäle, ruhig am Morgen.", "Nymphenburger Schlosspark"),
    P("Westpark", "Flache Runde um die Seen, gut für Anfänger.", "Westpark München"),
    P("Luitpoldpark", "Kurze Runde mit kleinem Hügel in Schwabing.", "Luitpoldpark München"),
  ]},
  { title: "Bouldern für Anfänger", emoji: "🧗", description: "Hallen mit leichten Routen und Einsteigerkursen.", places: [
    P("Boulderwelt München Ost", "Große Halle, Schnupperkurse regelmäßig.", "Boulderwelt München Ost"),
    P("Boulderwelt München West", "Viele leichte Boulder, danach Café.", "Boulderwelt München West"),
    P("DAV Kletterzentrum Thalkirchen", "Riesig, mit Boulderbereich drinnen und draußen.", "DAV Kletter- und Boulderzentrum München Süd Thalkirchen"),
    P("Einstein Boulderhalle", "Bouldern mit Bistro.", "Einstein Boulder München"),
  ]},

  // ── Anlässe ──
  { title: "Allein hingehen, ohne komisch zu wirken", emoji: "🙂", description: "Orte, an denen man allein gut aufgehoben ist.", places: [
    P("Vereinsheim", "Open Stage in Schwabing, man kommt schnell ins Gespräch.", "Vereinsheim Occamstraße 8"),
    P("Monopol Kino", "Kino mit Bar, allein ins Kino ist völlig normal.", "Monopol Kino Schleißheimer Straße 127"),
    P("Café Kosmos", "Bar am Hauptbahnhof, Tresen und Kicker.", "Café Kosmos Dachauer Straße 7"),
    P("Museum Brandhorst", "Museen sind allein oft am schönsten.", "Museum Brandhorst Theresienstraße 35a"),
    P("Bar Centrale", "Espresso oder Negroni am Tresen, allein ganz normal.", "Bar Centrale Ledererstraße 23"),
  ]},
  { title: "Geburtstag mit großer Runde", emoji: "🎉", description: "Platz für 8 und mehr. Vorher reservieren.", places: [
    P("Augustiner-Keller", "Viel Platz, drinnen und draußen.", "Augustiner-Keller Arnulfstraße 52"),
    P("Bahnwärter Thiel", "Für Runden, die danach noch tanzen wollen.", "Bahnwärter Thiel Tumblingerstraße 29"),
    P("Wirtshaus im Schlachthof", "Große Tische, bayerische Küche.", "Wirtshaus im Schlachthof Zenettistraße 9"),
    P("Giesinger Bräu", "Lange Tische, eigenes Bier.", "Giesinger Bräu Martin-Luther-Straße 2"),
    P("Löwenbräukeller", "Große Säle und Biergarten am Stiglmaierplatz.", "Löwenbräukeller Nymphenburger Straße 2"),
    P("Brauhaus am Kapuzinerplatz", "Eigenes Bier, große Tische.", "Brauhaus am Kapuzinerplatz 5"),
  ]},
  { title: "Spieleabend & Quiz", emoji: "🎲", description: "Pub-Quiz, Kicker und lange Tresen.", places: [
    P("Kilians Irish Pub", "Großer Irish Pub direkt an der Frauenkirche.", "Kilians Irish Pub Frauenplatz 11"),
    P("Molly Malone's", "Irish Pub in Haidhausen, gemütlich und laut.", "Molly Malone's Kellerstraße 21"),
    P("Kennedy's", "Großer Pub am Sendlinger Tor.", "Kennedy's Bar Restaurant Sendlinger-Tor-Platz"),
    P("Café Kosmos", "Kicker und Tresen.", "Café Kosmos Dachauer Straße 7"),
  ]},

  // ── Saison ──
  { title: "Januar: neu anfangen", emoji: "✨", expires: "2027-02-01T00:00:00+01:00", description: "Kurse, Sport und Neues, gut für die ersten Wochen im Jahr.", places: [
    P("Münchner Volkshochschule", "Kurse von Sprachen bis Kochen, Programm online.", "Münchner Volkshochschule Einsteinstraße 28"),
    P("Boulderwelt München Ost", "Einsteigerkurs, danach geht's allein weiter.", "Boulderwelt München Ost"),
    P("Müller'sches Volksbad", "Schwimmen statt Vorsatz.", "Müller'sches Volksbad Rosenheimer Straße 1"),
    P("Olympia-Schwimmhalle", "Bahnen ziehen im Olympiapark.", "Olympia-Schwimmhalle München"),
    P("Gasteig HP8", "Kultur und Vorträge zum Jahresanfang.", "Gasteig HP8 Hans-Preißinger-Straße 8"),
  ]},
];

// Gruppen (13 mit ★). Kategorien wie in der App (groupCategories).
export type Group = { name: string; about: string; category: string; women_only?: boolean; cover: string };
export const GROUPS: Group[] = [
  { name: "Laufen an der Isar", category: "Sport", cover: "Isar Munich river bank",
    about: "Feierabendrunden und Sonntagsläufe. Jedes Tempo, auch Anfänger." },
  { name: "Bouldern & danach was trinken", category: "Sport", cover: "Bouldering gym",
    about: "Zusammen in die Halle, danach auf ein Bier. Anfänger willkommen." },
  { name: "Padel & Tennis", category: "Sport", cover: "Padel court",
    about: "Spielpartner finden, Doppel voll machen, Plätze teilen." },
  { name: "Kicken & Volleyball", category: "Sport", cover: "Beach volleyball Munich",
    about: "Lockere Runden im Park oder am Beachplatz. Niemand muss gut sein." },
  { name: "Wandern & Berge", category: "Draußen", cover: "Bavarian Alps hiking trail",
    about: "Tagestouren mit dem Zug. Treffpunkt meist Hauptbahnhof, früh am Morgen." },
  { name: "Seen, Baden & Sauna", category: "Draußen", cover: "Starnberger See",
    about: "Im Sommer an den See, im Winter in die Sauna. Ganzjährig nass." },
  { name: "Afterwork & Drinks", category: "Ausgehen", cover: "Munich bar evening",
    about: "Nach der Arbeit ein Drink und neue Leute. Spontan und ohne Druck." },
  { name: "Essen gehen", category: "Essen & Trinken", cover: "Restaurant table friends",
    about: "Neue Restaurants testen. Zu viert lässt sich mehr bestellen." },
  { name: "Kaffee & Brunch", category: "Essen & Trinken", cover: "Viktualienmarkt",
    about: "Am Wochenende langsam starten: Brunch, Kaffee, Spaziergang." },
  { name: "Spieleabend & Pub-Quiz", category: "Spiele", cover: "Board game",
    about: "Quiz im Pub, Brettspiele, Karaoke. Allein kommen ist ausdrücklich erwünscht." },
  { name: "Kultur, Kino & Comedy", category: "Kultur", cover: "Pinakothek der Moderne",
    about: "Ausstellungen, Kino, Open Mic. Danach reden wir drüber." },
  { name: "Neu in der Stadt", category: "Ausgehen", cover: "Marienplatz Munich",
    about: "Für alle, die gerade hergezogen sind. Jede Woche irgendwo anders, immer mit neuen Leuten." },
  { name: "Nur für Frauen", category: "Ausgehen", women_only: true, cover: "Englischer Garten",
    about: "Für Frauen, die lieber unter Frauen starten. Von Kaffee bis Konzert." },
];
