# Erzeugt die Wortmarke „¡dale“ als Vektor (SVG + Dart-Pfade) aus Bricolage Grotesque
# (opsz 96, wght 800, wdth 100), so wie im gewählten Logo-Entwurf (15.12.2026, Schriftzug 4).
import sys, json
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.pens.transformPen import TransformPen
import uharfbuzz as hb
src, out_svg_dir, out_dart = sys.argv[1], sys.argv[2], sys.argv[3]
FS = 104.0; K = FS / 1000.0
data = open(src, 'rb').read()
face = hb.Face(data); font = hb.Font(face)
font.set_variations({'opsz': 96, 'wght': 800, 'wdth': 100})
buf = hb.Buffer(); buf.add_str('dale'); buf.guess_segment_properties()
hb.shape(font, buf, {'kern': True, 'liga': True})
tt = instantiateVariableFont(TTFont(src), {'opsz': 96, 'wght': 800, 'wdth': 100})
gs = tt.getGlyphSet(); order = tt.getGlyphOrder()
BASE = 86.32  # Grundlinie in px ab Oberkante (CSS line-height 1, 104 px)
x = 40.0      # Zeichen 32 px + 8 px Abstand
rec = RecordingPen()
for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
    name = order[info.codepoint]
    tp = TransformPen(rec, (K, 0, 0, -K, x + pos.x_offset * K, BASE - pos.y_offset * K))
    gs[name].draw(tp)
    x += pos.x_advance * K - 0.03 * FS
# Zeichen „¡“: viewBox 0 0 40 100 auf 32x80 px, unten bündig mit Zeilenbox (104 px)
G = 0.8; GY = 24.0
def g(px, py): return (px * G, py * G + GY)
# Begrenzung: Zeichen x 2..30, y 28.8..97.2 (mit Kontur 2.5); Wort: aus Pfad
pts = [p for op, args in rec.value for p in args]
minx = 2.0; maxx = max(p[0] for p in pts); miny = min(min(p[1] for p in pts), 28.8); maxy = max(max(p[1] for p in pts), 97.2)
W = maxx - minx; H = maxy - miny
def T(p): return ((p[0] - minx) / H, (p[1] - miny) / H)  # normiert: Höhe = 1
# Dart-Ausgabe
lines = []
for op, args in rec.value:
    a = [T(p) for p in args]
    if op == 'moveTo': lines.append(f"    ..moveTo({a[0][0]:.5f}, {a[0][1]:.5f})")
    elif op == 'lineTo': lines.append(f"    ..lineTo({a[0][0]:.5f}, {a[0][1]:.5f})")
    elif op == 'qCurveTo':
        # TrueType: implizite Punkte auflösen
        ps = a
        for i in range(len(ps) - 1):
            c = ps[i]
            e = ps[i + 1] if i == len(ps) - 2 else ((ps[i][0] + ps[i+1][0]) / 2, (ps[i][1] + ps[i+1][1]) / 2)
            lines.append(f"    ..quadraticBezierTo({c[0]:.5f}, {c[1]:.5f}, {e[0]:.5f}, {e[1]:.5f})")
    elif op == 'curveTo': lines.append(f"    ..cubicTo({a[0][0]:.5f}, {a[0][1]:.5f}, {a[1][0]:.5f}, {a[1][1]:.5f}, {a[2][0]:.5f}, {a[2][1]:.5f})")
    elif op in ('closePath', 'endPath'): lines.append("    ..close()")
    else: raise SystemExit(op)
def gp(px, py):
    q = g(px, py); t = T(q); return f"{t[0]:.5f}, {t[1]:.5f}"
dot_c = T(g(20, 14)); dot_r = 8 * G / H
glyph = [
  f"    ..moveTo({gp(20,34)})",
  f"    ..cubicTo({gp(22.5,42)}, {gp(35,54)}, {gp(35,74)})",
  f"    ..arcToPoint(const Offset({gp(5,74)}), radius: const Radius.circular({15*G/H:.5f}))",
  f"    ..cubicTo({gp(5,54)}, {gp(17.5,42)}, {gp(20,34)})",
  "    ..close()",
]
dart = f"""// GENERIERT von tool/brand_icons/wordmark.py, nicht von Hand ändern.
// Wortmarke „¡dale“ (Logo 15.12.2026): Zeichen + Bricolage Grotesque ExtraBold (opsz 96).
// Koordinaten normiert auf Höhe 1.
import 'dart:ui';

const double daleLogoAspect = {W / H:.5f};

/// Breite des Zeichens „¡“ samt Kontur, bezogen auf die Logo-Höhe.
const double daleGlyphWidth = {28.0 / H:.5f};

/// Konturbreite des Tropfens (weiche Spitze), bezogen auf die Logo-Höhe.
const double daleGlyphStroke = {5 * G / H:.5f};

Offset get daleDotCenter => const Offset({dot_c[0]:.5f}, {dot_c[1]:.5f});
const double daleDotRadius = {dot_r:.5f};

Path daleDropPath() => Path()
{chr(10).join(glyph)};

Path daleWordPath() => Path()
{chr(10).join(lines)};
"""
open(out_dart, 'w').write(dart)
# SVGs (Beere, Tinte, Weiß)
def svgpath():
    sp = SVGPathPen(None, ntos=lambda v: f"{v:.2f}")
    tp = TransformPen(sp, (1, 0, 0, 1, -minx, -miny)); rec.replay(tp); return sp.getCommands()
wd = svgpath()
def svg(gc, wc):
    tr = f"translate({-minx + 0:.2f},{GY - miny:.2f}) scale({G})"
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W:.2f} {H:.2f}" width="{W*4:.0f}" height="{H*4:.0f}">'
            f'<g transform="{tr}"><circle cx="20" cy="14" r="8" fill="{gc}"/><path d="M20 34 C22.5 42 35 54 35 74 A15 15 0 0 1 5 74 C5 54 17.5 42 20 34 Z" fill="{gc}" stroke="{gc}" stroke-width="5" stroke-linejoin="round"/></g>'
            f'<path d="{wd}" fill="{wc}"/></svg>')
for n, gc, wc in [('beere', '#C8466E', '#C8466E'), ('tinte', '#C8466E', '#111111'), ('hell', '#C8466E', '#F5F5F5'), ('weiss', '#FFFFFF', '#FFFFFF')]:
    open(f"{out_svg_dir}/dale-logo-{n}.svg", 'w').write(svg(gc, wc))
print('W/H', W / H, 'H px', H)
