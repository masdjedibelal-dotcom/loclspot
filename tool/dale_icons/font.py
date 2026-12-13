import sys, os
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
from icons import ICONS
from picosvg.svg import SVG
import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.transformPen import TransformPen
from fontTools.svgLib.path import SVGPath
from fontTools.pens.cu2quPen import Cu2QuPen
UPM=1024; scale=UPM/24
names=list(ICONS)
def to_path(d):
    p=pathops.Path()
    SVGPath.fromstring(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="{d}"/></svg>').draw(p.getPen())
    return p
def glyph(path):
    svg=SVG.parse(path).topicosvg()
    black=pathops.Path(); white=pathops.Path()
    for sh in svg.shapes():
        p=to_path(sh.d)
        tgt = white if sh.fill.lower() in ('#fff','#ffffff','white') else black
        tgt.addPath(p) if False else None
        (white if tgt is white else black).__init__  # noop
        if tgt is white: white=pathops.op(white,p,pathops.PathOp.UNION)
        else: black=pathops.op(black,p,pathops.PathOp.UNION)
    res=pathops.op(black,white,pathops.PathOp.DIFFERENCE)
    pen=TTGlyphPen(None)
    tp=TransformPen(Cu2QuPen(pen,1.0,reverse_direction=True),(scale,0,0,-scale,0,UPM*0.875))
    res.draw(tp)
    return pen.glyph()
glyphs={}; cmap={}; order=['.notdef']
for i,n in enumerate(names):
    glyphs[n]=glyph(os.path.join(HERE,f'svg/{n}.svg')); order.append(n); cmap[0xE000+i]=n
    glyphs[n+'_b']=glyph(os.path.join(HERE,f'svg/{n}_b.svg')); order.append(n+'_b'); cmap[0xE100+i]=n+'_b'
glyphs['.notdef']=TTGlyphPen(None).glyph()
fb=FontBuilder(UPM,isTTF=True)
fb.setupGlyphOrder(order); fb.setupCharacterMap(cmap); fb.setupGlyf(glyphs)
fb.setupHorizontalMetrics({g:(UPM,0) for g in order})
fb.setupHorizontalHeader(ascent=int(UPM*0.875),descent=-int(UPM*0.125))
fb.setupNameTable({'familyName':'DaleIcons','styleName':'Regular'})
fb.setupOS2(sTypoAscender=int(UPM*0.875),sTypoDescender=-int(UPM*0.125),usWinAscent=int(UPM*0.875),usWinDescent=int(UPM*0.125))
fb.setupPost()
fb.save(os.path.join(HERE,'DaleIcons.ttf'))
print(len(names))
