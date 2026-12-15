// Erzeugt den Body für die Edge Function dale-content aus content.ts:
// node --experimental-strip-types tool/dale_content_body.mjs > body.json
import { LISTS, GROUPS } from "../supabase/functions/dale-content/content.ts";
const strip = (l) => ({ ...l, places: l.places.map(({ q, note, name }) => ({ q, note, name })) });
console.log(JSON.stringify({ lists: LISTS.map(strip), groups: GROUPS }));
