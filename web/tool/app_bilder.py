"""App-Bilder für die Website aus rohen App-Screenshots (z. B. store-screens/roh-v4).

    python3 tool/app_bilder.py <ordner-mit-pngs>

Erwartet Dateien, deren Name mit der Nummer beginnt (01-home.png, 02-...).
Welche Nummer auf welches Website-Bild geht, steht in ZIEL. Schreibt WebP mit
600 px Breite nach public/img/app/ (klein genug fürs Handy, scharf im Rahmen).
"""
import sys, glob, os
from PIL import Image

ZIEL = {  # Website-Name: Präfix der Rohdatei
    "home": "01", "aktivitaet": "02", "connecten": "03", "community": "04", "picks": "05",
}
src = sys.argv[1]
out = os.path.join(os.path.dirname(__file__), "..", "public", "img", "app")
os.makedirs(out, exist_ok=True)
for name, pre in ZIEL.items():
    if len(sys.argv) > 2 + list(ZIEL).index(name):  # optional: Dateien direkt angeben
        f = sys.argv[2 + list(ZIEL).index(name)]
    else:
        hits = sorted(glob.glob(os.path.join(src, pre + "-*.png")))
        if not hits:
            print("fehlt:", name); continue
        f = hits[0]
    im = Image.open(f).convert("RGB")
    w = 600
    im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)
    im.save(os.path.join(out, name + ".webp"), "WEBP", quality=86, method=6)
    print(name, "<-", os.path.basename(f), im.size)
