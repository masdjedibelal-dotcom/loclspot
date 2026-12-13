import sys, os, io
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
from icons import ICONS
import cairosvg
from PIL import Image, ImageDraw, ImageFont
os.makedirs(os.path.join(HERE,'svg'),exist_ok=True)
def wrap(b): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">{b}</svg>'
for k,(fr,bk) in ICONS.items():
    open(os.path.join(HERE,f'svg/{k}.svg'),'w').write(wrap(fr))
    open(os.path.join(HERE,f'svg/{k}_b.svg'),'w').write(wrap(bk))
F=os.path.join(HERE,'../../assets/fonts/')
f=ImageFont.truetype(F+'PlusJakartaSans-Bold.ttf',20); ft=ImageFont.truetype(F+'BricolageGrotesque-ExtraBold.ttf',40)
cols=6; cell=180; names=list(ICONS); rows=(len(names)+cols-1)//cols
W=Image.new('RGB',(cols*cell, rows*cell+90),'#FFFFFF'); d=ImageDraw.Draw(W)
d.text((24,22),'dale Icons',fill='#111111',font=ft)
cols_=['#C8466E','#1F5E96','#2F6B4F','#5B3FB0','#8A6510','#111111']
def png(svg,col,a):
    im=Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.replace('#000',col).encode(),output_width=88,output_height=88))).convert('RGBA')
    if a<1:
        al=im.split()[3].point(lambda v:int(v*a)); im.putalpha(al)
    return im
for i,n in enumerate(names):
    x=(i%cols)*cell; y=(i//cols)*cell+90; col=cols_[i%len(cols_)]
    fr,bk=ICONS[n]
    b=png(wrap(bk),col if col!='#111111' else '#C8466E',0.28); fi=png(wrap(fr),col,1)
    W.paste(b,(x+46,y+24),b); W.paste(fi,(x+46,y+24),fi)
    tw=d.textlength(n,font=f); d.text((x+cell/2-tw/2,y+130),n,fill='#6B6B6B',font=f)
W.save(os.path.join(HERE,'preview.png'))
