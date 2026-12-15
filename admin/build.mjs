// Baut das Admin-Dashboard nach dist/: bündelt src/main.js (mit supabase-js) und kopiert index.html, style.css, Schriften.
// Die Supabase-Adresse und der öffentliche Schlüssel sind nicht geheim (wie in der App).
// Alles Geheime liegt in der Edge Function "admin" in Supabase.
import { build, context } from "esbuild";
import { cpSync, rmSync, mkdirSync } from "node:fs";

const SUPABASE_URL = process.env.SUPABASE_URL || "https://udawplxnzxhichyrjtii.supabase.co";
const SUPABASE_KEY = process.env.SUPABASE_PUBLISHABLE_KEY || "sb_publishable_7h0rOkD0R9OL8X2Q5KJfFg_-GaHLIgP";

rmSync("dist", { recursive: true, force: true });
mkdirSync("dist/fonts", { recursive: true });
cpSync("src/index.html", "dist/index.html");
cpSync("src/style.css", "dist/style.css");
cpSync("src/favicon.svg", "dist/favicon.svg");
for (const f of ["BricolageGrotesque-ExtraBold.ttf", "PlusJakartaSans-Regular.ttf", "PlusJakartaSans-SemiBold.ttf", "PlusJakartaSans-Bold.ttf"]) {
  cpSync(`../web/public/fonts/${f}`, `dist/fonts/${f}`);
}

const opts = {
  entryPoints: ["src/main.js"],
  bundle: true,
  minify: true,
  format: "esm",
  target: "es2020",
  outfile: "dist/app.js",
  define: { __SUPABASE_URL__: JSON.stringify(SUPABASE_URL), __SUPABASE_KEY__: JSON.stringify(SUPABASE_KEY) },
};
if (process.argv.includes("--serve")) {
  const ctx = await context({ ...opts, minify: false });
  await ctx.watch();
  const { port } = await ctx.serve({ servedir: "dist", port: 8787, fallback: "dist/index.html" });
  console.log(`Dashboard läuft auf http://localhost:${port}`);
} else {
  await build(opts);
  console.log("dist/ fertig");
}
