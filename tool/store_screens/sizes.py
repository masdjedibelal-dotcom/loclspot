# Aus master/ (1320x2868) die Store-Größen machen, ohne Alpha: python3 sizes.py <ausgabe-ordner>
import sys, os
from PIL import Image
out = sys.argv[1]
sizes = {'6.9': (1320, 2868), '6.5': (1284, 2778), '6.3': (1206, 2622)}
for name in sorted(os.listdir(os.path.join(out, 'master'))):
    if not name.endswith('.png'): continue
    im = Image.open(os.path.join(out, 'master', name)).convert('RGB')
    for label, (w, h) in sizes.items():
        d = os.path.join(out, f'iphone-{label}'); os.makedirs(d, exist_ok=True)
        r = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)
        r = r.crop((0, 0, w, h)) if r.height >= h else r.resize((w, h), Image.LANCZOS)
        r.save(os.path.join(d, name))
    p = os.path.join(out, 'vorschau'); os.makedirs(p, exist_ok=True)
    im.resize((600, 1304), Image.LANCZOS).save(os.path.join(p, name.replace('.png', '.jpg')), quality=86)
print('fertig')
