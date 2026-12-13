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
F=os.path.join(HERE,'../../assets/fonts/') if os.path.exists(os.path.join(HERE,'../../assets/fonts/')) else '/home/user/repo/assets/fonts/'
f=ImageFont.truetype(F+'PlusJakartaSans-Bold.ttf',20); ft=ImageFont.truetype(F+'BricolageGrotesque-ExtraBold.ttf',40)
cols=6; cell=180; names=list(ICONS); rows=(len(names)+cols-1)//cols
W=Image.new('RGB',(cols*cell, rows*cell+90),'#FFFFFF'); d=ImageDraw.Draw(W)
d.text((24,22),'dale Icons',fill='#111111',font=ft)
pal=[('#C8466E','#F2C255'),('#1F5E96','#E07A9A'),('#2F6B4F','#F2C255'),('#5B3FB0','#4FA6E0'),('#8A6510','#E07A9A'),('#111111','#E07A9A')]
def png(svg,col,a):
    # weiße Teile = Löcher (wie in der Schrift)
    im=Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.replace('#fff','#FFFFFE').replace('#000',col).encode(),output_width=88,output_height=88))).convert('RGBA')
    px=im.load()
    for yy in range(im.size[1]):
        for xx in range(im.size[0]):
            r_,g_,b_,a_=px[xx,yy]
            if (r_,g_,b_)==(255,255,254): px[xx,yy]=(0,0,0,0)
            elif a<1: px[xx,yy]=(r_,g_,b_,int(a_*a))
    return im
for i,n in enumerate(names):
    x=(i%cols)*cell; y=(i//cols)*cell+90; col,acc=pal[i%len(pal)]
    fr,bk=ICONS[n]
    b=png(wrap(bk),acc,0.6); fi=png(wrap(fr),col,1)
    W.paste(b,(x+46,y+24),b); W.paste(fi,(x+46,y+24),fi)
    tw=d.textlength(n,font=f); d.text((x+cell/2-tw/2,y+130),n,fill='#6B6B6B',font=f)
W.save(os.path.join(HERE,'preview.png'))
