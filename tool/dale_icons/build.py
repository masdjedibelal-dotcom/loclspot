import sys; import os
HERE=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,HERE)
from icons import ICONS
for k,v in ICONS.items():
    open(os.path.join(HERE, f'svg/{k}.svg'),'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">{v}</svg>')
# preview sheet
import cairosvg
from PIL import Image, ImageDraw, ImageFont
import io
cols=6; cell=180
names=list(ICONS)
rows=(len(names)+cols-1)//cols
W=Image.new('RGB',(cols*cell, rows*cell+90),'#F7F7F7')
d=ImageDraw.Draw(W)
try: f=ImageFont.truetype('assets/fonts/PlusJakartaSans-Bold.ttf',20); ft=ImageFont.truetype('assets/fonts/BricolageGrotesque-ExtraBold.ttf',40)
except: f=ft=None
d.text((24,22),'dale Icons',fill='#111111',font=ft)
tints=[('#FFF0C2','#8A6510'),('#CFEFFF','#1F5E96'),('#D9F7EC','#2F6B4F'),('#E6DEFF','#5B3FB0'),('#FFD6E4','#A0365A')]
for i,n in enumerate(names):
    x=(i%cols)*cell; y=(i//cols)*cell+90
    bg,fg=tints[i%5]
    d.rounded_rectangle((x+30,y+12,x+150,y+132),radius=34,fill=bg)
    svg=open(os.path.join(HERE, f'svg/{n}.svg')).read().replace('#000',fg)
    png=cairosvg.svg2png(bytestring=svg.encode(),output_width=72,output_height=72)
    im=Image.open(io.BytesIO(png)).convert('RGBA')
    W.paste(im,(x+54,y+36),im)
    tw=d.textlength(n,font=f)
    d.text((x+cell/2-tw/2,y+142),n,fill='#444444',font=f)
W.save(os.path.join(HERE, f'preview.png'))
