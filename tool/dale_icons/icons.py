# dale Icons v3 "Sticker": verspielt wie die App. Kräftige gefüllte Formen,
# leicht schräg (wie die Sticker im Login), kleine Gesichter/Funkel-Details,
# dahinter ein weicher, unregelmäßiger Klecks (zweite Farbe in der App).
import math, re, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import ICONS as BASE, F, S, E

def blob(cx, cy, r, seed=0):
    # unregelmäßiger, weicher Klecks (6 Punkte, Catmull-Rom → Bezier)
    k = [1.0, 0.86, 1.06, 0.9, 1.04, 0.84]
    pts = []
    for i in range(6):
        a = math.pi * 2 * i / 6 + seed
        rr = r * k[(i + int(seed * 3)) % 6]
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    d = f'M{pts[0][0]:.2f} {pts[0][1]:.2f}'
    n = len(pts)
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f'C{c1[0]:.2f} {c1[1]:.2f} {c2[0]:.2f} {c2[1]:.2f} {p2[0]:.2f} {p2[1]:.2f}'
    return f'<path fill="#000" d="{d}z"/>'

W = 'fill="#fff"'
SW = 'fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="round"'
def face(x, y, s=1.0):
    # zwei Punkt-Augen + Lächeln (als Aussparung, weiß = später Loch)
    return (f'<circle {W} cx="{x-1.6*s:.2f}" cy="{y:.2f}" r="{0.9*s:.2f}"/><circle {W} cx="{x+1.6*s:.2f}" cy="{y:.2f}" r="{0.9*s:.2f}"/>'
            f'<path {SW} d="M{x-1.5*s:.2f} {y+1.6*s:.2f}q{1.5*s:.2f} {1.3*s:.2f} {3*s:.2f} 0"/>')

FACES = {
    'cafe': face(10, 13.6), 'shopping': face(12, 14.5), 'home': '', 'bell': face(12, 10.5),
    'chat': face(12, 11), 'camera': '', 'today': '', 'feed': '',
}
SPARK = lambda x, y, s: f'<path {F} d="M{x} {y-s}c{.15*s} {.85*s} {.15*s} {.85*s} {s} {s}c-{.85*s} {.15*s} -{.85*s} {.15*s} -{s} {s}c-{.15*s} -{.85*s} -{.15*s} -{.85*s} -{s} -{s}c{.85*s} -{.15*s} {.85*s} -{.15*s} {s} -{s}z"/>'
EXTRA = {
    'event': SPARK(20.5, 4, 2.2), 'foryou': '', 'today': SPARK(20.8, 3.2, 1.8), 'crowd': SPARK(19.5, 5, 1.8),
    'activity': SPARK(20.8, 3, 1.8), 'live': SPARK(20, 18.5, 1.8), 'place': SPARK(20, 4.5, 1.8),
}
BLOBS = {}
ICONS = {}
for i, (k, (fr, bk)) in enumerate(BASE.items()):
    # Klecks: an Position/Größe des alten Flecks, aber unregelmäßig
    m = re.search(r'cx="([\d.]+)" cy="([\d.]+)" r="([\d.]+)"', bk)
    if m and bk.count('<') == 1:
        cx, cy, r = map(float, m.groups())
        bk = blob(cx, cy, r * 1.08, seed=i * 0.7)
    front = fr + FACES.get(k, '') + EXTRA.get(k, '')
    ICONS[k] = (f'<g transform="rotate(-7 12 12)">{front}</g>', f'<g transform="rotate(9 12 12)">{bk}</g>')
