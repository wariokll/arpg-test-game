#!/usr/bin/env python3
"""Read Godot's recorded Controls and actual arena commands. Pillow rasterization, not a native screenshot."""
from pathlib import Path
import math,json,sys
from PIL import Image,ImageDraw,ImageFont,ImageColor
from functools import lru_cache
ROOT=Path(__file__).resolve().parents[1]/'game'
@lru_cache(maxsize=32)
def font(px):return ImageFont.truetype('DejaVuSans.ttf',px)
def rgba(s):return ImageColor.getcolor(s,'RGBA')
def rect(pos):
    x,y,w,h=pos; l,t=round(x),round(y)
    return (l,t,round(x+w),round(y+h))
def fill(d,b,c):
    if b[2]>b[0] and b[3]>b[1]: d.rectangle((b[0],b[1],b[2]-1,b[3]-1),fill=c)
def frame(d,o,b):
    if 'fill' in o:fill(d,b,o['fill'])
    if 'border' in o:
        l,t,r,bt=b; e=o['edge'];ml,mt,mr,mb=o['border']
        for z in [(l,t,l+ml,bt),(l,t,r,t+mt),(r-mr,t,r,bt),(l,bt-mb,r,bt)]:fill(d,z,e)
def pic(path,base):return Image.open(ROOT/path[6:] if path.startswith('res://') else base/path).convert('RGBA')
def arena(rec,base):
    l,t,r,b=rect(rec['rect']);im=Image.new('RGBA',(r-l,b-t),'#16212a')
    for o in rec['ops']:
        if o['type']=='sprite':
            x,y,r,b=rect(o['rect']);tex=pic(o['path'],base)
            color=rgba(o['color'])
            if color!=(255,255,255,255):tex=Image.merge('RGBA',[c.point([round(i*v/255) for i in range(256)]) for c,v in zip(tex.split(),color)])
            tex=tex.resize((max(1,r-x),max(1,b-y)),Image.Resampling.NEAREST); im.alpha_composite(tex,(x,y))
        else:
            layer=Image.new('RGBA',im.size);d=ImageDraw.Draw(layer)
            pts=list(map(tuple,o['points']))
            if o['type']=='line':d.line(pts,fill=o['color'],width=max(1,round(o['width'])),joint='curve')
            else:d.polygon(pts,fill=o['color'])
            im.alpha_composite(layer)
    return im
def lines(text,f,maxw,wrap):
    result=[]
    for raw in text.split('\n'):
        if not wrap:result.append(raw);continue
        row=''
        for word in raw.split(' '):
            cand=row+' '+word if row else word
            if row and f.getlength(cand)>maxw:result.append(row);row=word
            else:row=cand
        result.append(row)
    return result
def output(src):
    rec=json.loads(src.read_text());w,h=rec['size'];im=Image.new('RGBA',(w,h),'#121821')
    for o in rec['ui']:
        b=tuple(map(int,rect(o['box'])));l,t,r,bt=b;k=o['kind']
        layer=Image.new('RGBA',im.size);d=ImageDraw.Draw(layer)
        if k in ['bar','panel','fill','button']:frame(d,o,b)
        if k=='arena' and rec['arena']:layer.alpha_composite(arena(rec['arena'],src.parent),(l,t))
        if k=='bar':fill(d,(l,t,l+round((r-l)*o['ratio']),bt),o['ink'])
        if k=='picture' and o['path']:
            tx=pic(o['path'],src.parent);s=min((r-l)/tx.width,(bt-t)/tx.height)
            dw,dh=round(tx.width*s),round(tx.height*s)
            if dw and dh:layer.alpha_composite(tx.resize((dw,dh),Image.Resampling.NEAREST),(l+(r-l-dw)//2,t+(bt-t-dh)//2))
        if k in ['label','button']:
            tx,ty,rx,by=b
            if k=='button':
                tx+=11;rx-=11
                if o['icon']:
                    ico=pic(o['icon'],src.parent).resize((20,20),Image.Resampling.NEAREST)
                    layer.alpha_composite(ico,(tx,t+max(0,(bt-t-20)//2)));tx+=27
                if o.get('focus'):d.rectangle((l+1,t+1,r-2,bt-2),outline=o['focus'],width=2)
            f=font(o['px']);ls=lines(o['text'],f,rx-tx,o['wrap'])
            lineh=round(o['px']*1.22);total=lineh*len(ls);y=ty+max(0,(by-ty-total)//2)
            for s in ls:
                x=tx if o['align']==0 else tx+(rx-tx-f.getlength(s))*(0.5 if o['align']==1 else 1)
                d.text((round(x),y),s,font=f,fill=o['ink'],anchor='lt');y+=lineh
        if 'clip' in o:
            bounds=rect(o['clip']);layer2=Image.new('RGBA',im.size);layer2.paste(layer.crop(bounds),(bounds[0],bounds[1]));layer=layer2
        im.alpha_composite(layer)
    final=Image.new('RGB',(w,h+20),'#10161e');final.paste(im,(0,0));d=ImageDraw.Draw(final)
    d.text((9,h+4),'Проверочный кадр: геометрия интерфейса Godot, растровая реконструкция • не нативный скриншот',font=font(10),fill='#b0bdc4')
    final.save(src.with_suffix('.png'),optimize=True)
for path in sys.argv[1:]:output(Path(path))
