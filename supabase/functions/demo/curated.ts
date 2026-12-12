// Redaktions-Listen vom Konto "dale" (kein Demo-Bot: bleibt, wenn die Bots abgeschaltet werden).
// Von Belal freigegeben am 12.12.2026 (Doc "dale-Listen Entwurf").
// Aufruf: {"action":"curated"} = Probelauf (nur prüfen), {"action":"curated","write":true} = einspielen.
// Jeder Ort wird über Google Places geprüft: geöffnet, Bewertung, genug Bewertungen.
import { category } from "./cats.ts";

type Place = { q: string; note: string; name: string };
type CList = { title: string; emoji: string; description: string; fresh?: boolean; expires?: string; places: Place[] };

const P = (name: string, note: string, q?: string): Place => ({ name, note, q: q ?? name });

export const DALE_LISTS: CList[] = [
  { title: "Gerade gehypt", emoji: "🔥", fresh: true, description: "Neu seit 2025/26, und alle reden drüber.", places: [
    P("Fluffy Fuwa", "Soufflé-Pancakes in Pink. Keine Reservierung, rund 20 Minuten warten.", "Fluffy Fuwa Türkenstraße 26"),
    P("Orfanōs Croissanterie", "Rund 10 Croissant-Sorten, die täglich wechseln.", "Orfanos Croissanterie Mainzerstraße 1"),
    P("Sprizzeria", "Über 25 Spritz-Varianten, teils zum Selberzapfen.", "Sprizzeria Occamstraße 5"),
    P("SPIN Bar", "Listening Bar mit über 2.000 Platten. Nur Do–Sa.", "SPIN Bar Theklastraße 1"),
    P("Kencho Matcha", "Matcha, Pancakes und Ramen.", "Kencho Matcha Schellingstraße 15"),
    P("Lou Lou Tagesbar", "Small Plates zum Teilen, vom Frühstück bis abends.", "Lou Lou Tagesbar Türkenstraße 37"),
    P("Porto Nero", "Aperitivo-Bar: Porto Tonic, Pinsa, Sardinen.", "Porto Nero Neureutherstraße 21"),
    P("Yanova", "Sichuan zum Teilen, mit eigenem Karaoke-Raum.", "Yanova Sezuan Fusion Guardinistraße 98"),
    P("Bolzanino", "Südtiroler Sharing Plates.", "Bolzanino Giselastraße 10"),
    P("Bloomer", "Shared Plates in einem grünen, versteckten Hof.", "Bloomer Schellingstraße 147"),
  ]},
  { title: "Bars, über die München gerade redet", emoji: "🍸", description: "Die Bars, die gerade überall auftauchen.", places: [
    P("Boazn", "Beliebteste Bar 2026 im Leser-Voting von 1000things. Früher ein öffentliches Klo, heute mit DJs und Terrasse.", "Boazn Karl-Müller-Weg 2"),
    P("RIVA Bar", "Italo-Klassiker mit Terrazzo und Holz.", "RIVA Bar Tal 44"),
    P("Bar Centrale", "Espresso am Tag, Negroni am Abend.", "Bar Centrale Ledererstraße 23"),
    P("Zephyr Bar", "Kleine Bar mit preisgekrönten Drinks.", "Zephyr Bar Baaderstraße 68"),
    P("Les Fleurs du Mal", "Bar in der Bar über Schumann's, mit 9-Meter-Tresen aus einem einzigen Baum.", "Les Fleurs du Mal Odeonsplatz"),
    P("Call Soul", "Drinks aus dem Reagenzglas, die dampfen.", "Call Soul Breaking Bar Biedersteiner Straße 6"),
    P("Goldene Bar", "Im Haus der Kunst, spät noch Drinks, tagsüber Terrasse.", "Goldene Bar Haus der Kunst Prinzregentenstraße 1"),
    P("Schumann's", "Der Klassiker am Hofgarten, sonntags Aperitivo.", "Schumann's Bar am Hofgarten Odeonsplatz 6"),
    P("Paloma Bar", "Naturwein, günstige Drinks, oft DJs.", "Paloma Bar Barer Straße 40"),
  ]},
  { title: "Brunch, für den sich Anstehen lohnt", emoji: "🥞", description: "Die Antworten auf die Frage aller Fragen: Wo brunchen?", places: [
    P("Madam Anna Ekke", "Beliebtestes Frühstückslokal 2026 bei 1000things. Pancakes bis Shakshuka.", "Madam Anna Ekke Kolosseumstraße 6"),
    P("Gartensalon", "Nur am Wochenende, Kuchen im Hinterhofgarten.", "Gartensalon Türkenstraße 90"),
    P("ONOS Café", "Griechisches Frühstück in Blau-Weiß.", "ONOS Café Augsburger Straße 2"),
    P("Das Maria", "Frühstück bis 18 Uhr.", "Das Maria Klenzestraße 97"),
    P("OLEA", "Griechischer Brunch, French Toast probieren.", "OLEA Müllerstraße 49 München"),
    P("Helma", "Minimalistisch, mit Brooklyn-Cheesecake.", "Helma Café Preysingstraße 18"),
    P("Joon", "Avocado-Toast und fluffige Pancakes.", "Joon Theresienstraße 114"),
  ]},
  { title: "Maxvorstadt & Schwabing in 7 Orten", emoji: "🎓", description: "Das Viertel zwischen Uni, Museen und Englischem Garten.", places: [
    P("Lenbachhaus", "Blauer Reiter und ein ruhiger Garten.", "Lenbachhaus Luisenstraße 33"),
    P("Pinakothek der Moderne", "Kunst, Design, Architektur unter einem Dach.", "Pinakothek der Moderne Barer Straße 40"),
    P("Café Jasmin", "Café im 50er-Jahre-Stil, gute Kuchen.", "Café Jasmin Steinheilstraße 20"),
    P("Schall & Rauch", "Kleine Bar in der Schellingstraße, Studentenklassiker.", "Schall und Rauch Schellingstraße 22"),
    P("Elisabethmarkt", "Kleiner Markt, mittags ein guter Imbiss.", "Elisabethmarkt München"),
    P("Kaffeehaus Altschwabing", "Altes Schwabinger Kaffeehaus.", "Kaffeehaus Altschwabing Schellingstraße 56"),
  ]},
  { title: "Glockenbach & Isarvorstadt in 7 Orten", emoji: "🌈", description: "Bars, Cafés und Isar, alles zu Fuß.", places: [
    P("Gärtnerplatz", "Das Herz vom Viertel.", "Gärtnerplatz München"),
    P("Trachtenvogl", "Gemütlich, bekannt für heiße Schokolade.", "Trachtenvogl Reichenbachstraße 47"),
    P("Holy Home", "Kleine Bar, eng und laut, im besten Sinn.", "Holy Home Reichenbachstraße 21"),
    P("Flushing Meadows", "Rooftop-Bar über dem Glockenbach.", "Flushing Meadows Fraunhoferstraße 32"),
    P("Deutsche Eiche", "Wirtshaus und Dachterrasse, queere Institution.", "Hotel Deutsche Eiche Restaurant Reichenbachstraße 13"),
    P("Levante Glockenbach", "Mezze zum Teilen.", "Levante Mezze Bar Klenzestraße 62"),
    P("Alte Utting", "Ein Schiff auf einer Brücke, mit Bar.", "Alte Utting Lagerhausstraße 15"),
  ]},
  { title: "Haidhausen in 7 Orten", emoji: "🏘️", description: "Französisches Viertel, Kneipen und Isarhang.", places: [
    P("Wiener Platz", "Kleiner Markt mit Maibaum, Mittelpunkt vom Viertel.", "Wiener Platz München"),
    P("Johannis Café", "Kult-Boazn, seit Jahrzehnten unverändert.", "Johannis Café Johannisplatz 15"),
    P("Hofbräukeller", "Wirtshaus und Biergarten am Wiener Platz.", "Hofbräukeller Innere Wiener Straße 19"),
    P("Friedensengel", "Abends auf den Stufen sitzen, Blick über die Isar.", "Friedensengel München"),
    P("Maximilianeum", "Im Abendlicht von der Isar aus ansehen.", "Maximilianeum München"),
    P("Muffatwerk", "Konzerte und Partys direkt an der Isar.", "Muffatwerk Zellstraße 4"),
    P("Café Dankl", "Klein und gemütlich.", "Café Dankl München"),
  ]},
  { title: "Winter in München", emoji: "❄️", expires: "2027-01-07T00:00:00+01:00", description: "Bis zum 6. Januar: Märkte, Eis und Sauna.", places: [
    P("Theresienwiese", "Bis 31.12. Tollwood: Weihnachtsmarkt, Artistik und Silvesterparty.", "Theresienwiese München"),
    P("Pink Christmas", "Der queere Weihnachtsmarkt am Stephansplatz.", "Pink Christmas Stephansplatz München"),
    P("Christkindlmarkt am Marienplatz", "Einmal muss man durch.", "Christkindlmarkt Marienplatz München"),
    P("Alte Utting", "Weihnachtsmarkt auf dem Schiff.", "Alte Utting Lagerhausstraße 15"),
    P("Müller'sches Volksbad", "Schwimmen und Sauna im Jugendstil.", "Müller'sches Volksbad Rosenheimer Straße 1"),
    P("Prinzregentenstadion", "Eislaufen unter freiem Himmel.", "Prinzregentenstadion Eislaufen"),
  ]},
  { title: "Richtig guter Kaffee", emoji: "☕", description: "Specialty Coffee, für den man einen Umweg macht.", places: [
    P("Man versus Machine", "Helle Röstungen, keine Sirupe. Der Klassiker.", "Man versus Machine Müllerstraße 23"),
    P("Fausto Kaffeerösterei", "Am Auer Mühlbach, mit Sommerterrasse.", "Fausto Kaffeerösterei Birkenleiten 43"),
    P("Standl 20", "Kleines Markthäuschen, Espresso Tonic.", "Standl 20 Elisabethmarkt"),
    P("Vits der Kaffee", "Nur Kaffee, keine Show, hohe Fenster.", "Vits der Kaffee Rumfordstraße 49"),
    P("Suuapinga", "Puristisch, inzwischen fünf Standorte.", "Suuapinga Herzogstraße 85"),
    P("Sweet Spot", "Große Auswahl, Bohnen zum Mitnehmen.", "Sweet Spot Reichenbachstraße 38"),
    P("Alrighty", "Eigene Rösterei, Kaffee von Farmerinnen.", "Alrighty Café Rösterei Werksviertel"),
  ]},
  { title: "Leute kennenlernen, mit Programm", emoji: "🙋", description: "Orte, an denen man nicht nur rumsteht.", places: [
    P("Shamrock Irish Pub", "Pubquiz jeden Donnerstag, Deutsch und Englisch gemischt.", "Shamrock Irish Pub Trautenwolfstraße 6"),
    P("Boazn", "DJs und Tanzfläche, ein Publikum, das gern redet.", "Boazn Karl-Müller-Weg 2"),
    P("april ceramics", "Töpferkurse in kleinen Gruppen.", "april ceramics Arcisstraße 66"),
    P("Boulderwelt München Ost", "Am Boulder redet man automatisch mit Fremden.", "Boulderwelt München Ost"),
    P("Bahnwärter Thiel", "Konzerte und Partys in alten Waggons.", "Bahnwärter Thiel Tumblingerstraße"),
    P("Spielwiese Brettspielcafé", "Spiele leihen, an großen Tischen sitzen.", "Spielwiese Brettspielcafé Mariahilfplatz München"),
    P("Kulturdachgarten", "Dachgarten mit Programm.", "Kulturdachgarten München"),
  ]},
  { title: "Zum Teilen mit der ganzen Runde", emoji: "🍽️", description: "Wenn eine Aktivität vorbei ist und alle noch essen wollen.", places: [
    P("Shoo Loong Kan", "Hot Pot mit Sauce-Bar, perfekt für Gruppen.", "Shoo Loong Kan Hot Pot Theresienhöhe 5"),
    P("Preysinggarten", "Tapas und Paella.", "Preysinggarten Restaurant Preysingstraße 69 Haidhausen"),
    P("NENI München", "Teilen ist hier Pflicht.", "NENI München Bayerstraße"),
    P("Levante Glockenbach", "Mezze für den ganzen Tisch.", "Levante Mezze Bar Klenzestraße 62"),
    P("Augustiner Bräustuben", "Lange Tische, schnell Platz, bayerisch.", "Augustiner Bräustuben Landsberger Straße 19"),
    P("Cooperativa", "Italienisch, laut und herzlich.", "Cooperativa Restaurant München Jahnstraße"),
  ]},
];

// Bewertungsregel nur für Gastro; Plätze, Parks, Märkte, Events und Kultur zählen nicht nach Sternen.
const RATED = new Set(["cafe", "food", "bar", "nightlife"]);

async function lookup(q: string) {
  const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!,
      "X-Goog-FieldMask": "places.id,places.displayName,places.formattedAddress,places.location,places.primaryType,places.types,places.rating,places.userRatingCount,places.businessStatus",
    },
    body: JSON.stringify({
      textQuery: q.includes("München") ? q : `${q} München`, languageCode: "de", maxResultCount: 1,
      locationBias: { circle: { center: { latitude: 48.137, longitude: 11.575 }, radius: 20000 } },
    }),
  });
  return (await res.json()).places?.[0] ?? null;
}

export async function curated(db: any, opts: { write: boolean }) {
  const report: any[] = [];
  const cache = new Map<string, any>();
  // 1) Alle Orte prüfen
  const checked: { list: CList; rows: { p: Place; g: any; ok: boolean; why: string }[] }[] = [];
  for (const l of DALE_LISTS) {
    const rows = [];
    for (const p of l.places) {
      const g = cache.get(p.q) ?? await lookup(p.q);
      cache.set(p.q, g);
      let ok = !!g, why = g ? "" : "nicht gefunden";
      if (g && !/München|8[01]\d{3}/.test(g.formattedAddress ?? "")) { ok = false; why = `nicht in München: ${g.formattedAddress}`; }
      else if (g) {
        const cat = category(g.primaryType, g.types ?? []);
        const min = l.fresh ? 50 : 150;
        if (g.businessStatus && g.businessStatus !== "OPERATIONAL") { ok = false; why = g.businessStatus; }
        else if (RATED.has(cat) && (g.rating ?? 0) < 4.3) { ok = false; why = `Bewertung ${g.rating}`; }
        else if (RATED.has(cat) && (g.userRatingCount ?? 0) < min) { ok = false; why = `nur ${g.userRatingCount} Bewertungen`; }
      }
      rows.push({ p, g, ok, why });
      report.push({ list: l.title, name: p.name, google: g?.displayName?.text, address: g?.formattedAddress, type: g?.primaryType,
        rating: g?.rating, count: g?.userRatingCount, status: g?.businessStatus, ok, why });
    }
    checked.push({ list: l, rows });
  }
  if (!opts.write) return { dryRun: true, report };

  // 2) Konto "dale" (Redaktion, kein Demo-Bot)
  let { data: prof } = await db.from("profiles").select("id").eq("username", "dale").maybeSingle();
  if (!prof) {
    const { data, error } = await db.auth.admin.createUser({
      email: "redaktion@dale.invalid", email_confirm: true, user_metadata: { full_name: "dale" },
    });
    if (error || !data.user) return { error: `Konto: ${error?.message}` };
    prof = { id: data.user.id };
  }
  let avatar: string | null = null;
  try {
    const png = await fetch("https://raw.githubusercontent.com/masdjedibelal-dotcom/loclspot/claude/project-thread-mdz53q/assets/brand/dale-glyph-beere.png");
    if (png.ok) {
      const path = `${prof.id}/dale.png`;
      const up = await db.storage.from("avatars").upload(path, new Uint8Array(await png.arrayBuffer()), { contentType: "image/png", upsert: true });
      if (!up.error) avatar = db.storage.from("avatars").getPublicUrl(path).data.publicUrl;
    }
  } catch (_) { /* Avatar ist optional */ }
  await db.from("profiles").update({
    username: "dale", display_name: "dale", is_creator: true, is_demo: false,
    bio: "Die Redaktion von dale. Geprüfte Orte für alle, die neu in München sind.",
    ...(avatar ? { avatar_url: avatar } : {}),
  }).eq("id", prof.id);

  // 3) Listen anlegen (in Reihenfolge, damit created_at die Reihenfolge in der App ist)
  const lists: any[] = [];
  for (const { list, rows } of checked) {
    const { data: ex } = await db.from("lists").select("id").eq("owner_id", prof.id).eq("title", list.title).maybeSingle();
    let id = ex?.id;
    if (!id) {
      const { data: created, error } = await db.from("lists").insert({
        owner_id: prof.id, title: list.title, description: list.description, emoji: list.emoji, is_public: true,
        ...(list.expires ? { expires_at: list.expires } : {}),
      }).select("id").single();
      if (error || !created) { lists.push({ title: list.title, error: error?.message }); continue; }
      id = created.id;
      await new Promise((r) => setTimeout(r, 20));
    }
    const entries = [];
    let pos = 0;
    for (const r of rows.filter((x) => x.ok)) {
      const g = r.g;
      const { data: spot } = await db.from("spots").upsert({
        google_place_id: g.id, category: category(g.primaryType, g.types ?? []), city: "München",
        lat: g.location?.latitude, lng: g.location?.longitude, location_cached_at: new Date().toISOString(),
      }, { onConflict: "google_place_id" }).select("id").single();
      if (spot) entries.push({ list_id: id, spot_id: spot.id, position: pos++, note: r.p.note });
    }
    await db.from("list_spots").delete().eq("list_id", id);
    if (entries.length) await db.from("list_spots").insert(entries);
    lists.push({ title: list.title, spots: entries.length });
  }
  return { owner: prof.id, avatar: !!avatar, lists, skipped: report.filter((r) => !r.ok) };
}
