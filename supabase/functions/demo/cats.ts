// Kategorie aus Google-Typen: zuerst der Haupttyp (primaryType), erst dann die übrigen Typen.
// Früher wurden alle Typen zusammengeworfen, dadurch landeten Museen unter "outdoor"
// (tourist_attraction) und Bars mit Biergarten unter "outdoor".
export const PRIMARY: Record<string, string> = {
  cafe: "cafe", coffee_shop: "cafe", bakery: "cafe", breakfast_restaurant: "cafe", brunch_restaurant: "cafe",
  tea_house: "cafe", dessert_shop: "cafe", confectionery: "cafe", ice_cream_shop: "cafe", cafeteria: "cafe",
  bar: "bar", pub: "bar", wine_bar: "bar", cocktail_bar: "bar", lounge_bar: "bar", sports_bar: "bar", irish_pub: "bar", hookah_bar: "bar",
  beer_garden: "outdoor", brewery: "food", brewpub: "food",
  night_club: "nightlife", live_music_venue: "nightlife", dance_hall: "nightlife", karaoke: "nightlife", concert_hall: "nightlife",
  museum: "culture", art_gallery: "culture", art_museum: "culture", history_museum: "culture", movie_theater: "culture",
  performing_arts_theater: "culture", opera_house: "culture", cultural_center: "culture", library: "culture",
  park: "outdoor", city_park: "outdoor", garden: "outdoor", botanical_garden: "outdoor", beach: "outdoor", lake: "outdoor",
  river: "outdoor", hiking_area: "outdoor", observation_deck: "outdoor", plaza: "outdoor", market: "outdoor", farmers_market: "outdoor",
  gym: "sport", fitness_center: "sport", climbing_gym: "sport", sports_complex: "sport", sports_club: "sport", yoga_studio: "sport",
  swimming_pool: "sport", tennis_court: "sport", bowling_alley: "sport", ice_skating_rink: "sport", sports_activity_location: "sport",
};
export function category(primary: string | undefined, types: string[] = []): string {
  if (primary && PRIMARY[primary]) return PRIMARY[primary];
  if (primary && /restaurant/.test(primary)) return "food";
  for (const t of types) if (PRIMARY[t]) return PRIMARY[t];
  if (types.some((t) => /restaurant|food|meal/.test(t))) return "food";
  if (types.includes("tourist_attraction")) return "outdoor";
  return "other";
}

