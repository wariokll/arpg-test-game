#!/usr/bin/env python3
"""Paint the headless comparison, not a capture of the running game."""
import json
import sys
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

QUARRY = Path(__file__).resolve().parents[1] / "game/art/pixel_quarry"
STAGES = {
    "planted": ("01  УСТАНОВЛЕНА","Один столбик и петля"),
    "ready": ("02  ВОЗВРАТ ГОТОВ","Два столбика с перемычкой"),
    "recalled": ("03  ВОЗВРАТ","Узел в точке прибытия"),
    "expired": ("04  ИСТЕКЛА","Две половинки без перемычки"),
}
SZ=(224,156)

@lru_cache(maxsize=100)
def tex(path, size, color, omit=()):
    im=Image.open(path).convert("RGBA")
    if color!=(255,255,255,255):
        im=Image.merge("RGBA",[b.point([round(x*c/255) for x in range(256)])
                               for b,c in zip(im.split(),color)])
    for x,y in omit:
        im.putpixel((x,y),(0,0,0,0))
    return im.resize(size,Image.Resampling.NEAREST)

def card(ops):
    out=Image.new("RGBA",SZ,"#21323c")
    for i in range(10):
        for j in range(8):
            out.alpha_composite(tex(QUARRY/f"slab_{(i*17+j*19+i*j)%6}.png",(88,56),(255,255,255,255)),
                                (i*44-j*44-36,(i+j)*22-70))
    out.alpha_composite(tex(QUARRY/"bench.png",(186,96),(233,241,245,255)),(40,50))
    for op in ops:
        c=tuple(round(x*255) for x in op["color"])
        if op["type"]=="sprite":
            x,y,w,h=map(round,op["rect"])
            omit=tuple(tuple(map(int,point)) for point in op.get("omit",()))
            out.alpha_composite(tex(QUARRY/"thread_cues"/(op["key"]+".png"),(w,h),c,omit),(x,y))
            continue
        layer=Image.new("RGBA",SZ)
        d=ImageDraw.Draw(layer)
        pts=[tuple(map(round,p)) for p in op["points"]]
        if op["type"]=="line":
            d.line(pts,fill=c,width=max(1,round(op["width"])),joint="curve")
        else:
            d.polygon(pts,fill=c)
        out.alpha_composite(layer)
    return out

def coverage(ops, kind):
    mask=Image.new("L",SZ)
    d=ImageDraw.Draw(mask)
    for op in ops:
        if op["type"]!=kind:
            continue
        pts=[tuple(map(round,p)) for p in op["points"]]
        if kind=="line":
            d.line(pts,fill=255,width=max(1,round(op["width"])),joint="curve")
        else:
            d.polygon(pts,fill=255)
    return mask

@lru_cache(maxsize=4096)
def luminosity(pixel):
    linear=[x/12.92 if x<=0.04045 else ((x+0.055)/1.055)**2.4 for x in (z/255 for z in pixel[:3])]
    return sum(a*b for a,b in zip(linear,[0.2126,0.7152,0.0722]))

def verify_case(c):
    terrain=card([])
    raw=card(c["raw"])
    reference=card(c["danger"])
    painted=card(c["cue"]+c["danger"])
    lines=coverage(c["danger"],"line")
    filled=coverage(c["danger"],"fill")
    conflict=visible=changed=0
    for x in range(SZ[0]):
        for y in range(SZ[1]):
            base=reference.getpixel((x,y))
            shown=painted.getpixel((x,y))
            if lines.getpixel((x,y)):
                conflict+=raw.getpixel((x,y))!=terrain.getpixel((x,y))
                changed+=shown!=base
            elif shown!=base and filled.getpixel((x,y)):
                visible+=(luminosity(shown)+0.05)/(luminosity(base)+0.05)>=3.0
    print(f'{c["name"]}: {visible}px ≥3:1, {conflict}px raw intersections, {changed}px enemy line changed')
    return (visible,conflict,changed)

def write(src, dst):
    data=json.loads(src.read_text(encoding="utf-8"))
    entries=data["cards"]
    counts=[verify_case(case) for case in data["cases"]]
    assert len(counts)==48
    assert all(c[2]==0 for c in counts) and sum(c[1] for c in counts)>0, "enemy strokes must be byte-identical"
    assert all(stat[0]>=12 for case,stat in zip(data["cases"],counts) if case["role"]=="fill"), "at least 12 pixels of true 3:1 local contrast after fill"
    min_contrast=min(stat[0] for case,stat in zip(data["cases"],counts) if case["role"]=="fill")
    sum_hatch=sum(stat[1] for case,stat in zip(data["cases"],counts) if case["role"]=="fill")
    sum_edge=sum(stat[1] for case,stat in zip(data["cases"],counts) if case["role"]=="edge")
    assert sum_hatch>0 and sum_edge>0, "both hatch and contour truly crossed the raw cue pixels"
    print(f"RETURN THREAD RASTER PASS cases={len(counts)} min_contrast_px={min_contrast} hatch_overlap={sum_hatch} edge_overlap={sum_edge} enemy_pixels_changed=0")
    out=Image.new("RGBA",(960,590),"#12212b")
    d=ImageDraw.Draw(out)
    def label(at,s,size,c):
        d.text(at,s,fill=c,font=ImageFont.truetype("DejaVuSans.ttf",size))
    label((22,15),"КАРЬЕР  /  ВОЗВРАТНАЯ НИТЬ",24,"#e6ebe2")
    label((23,49),"Реконструкция пиксельных команд, не нативный кадр игры",13,"#8aa6a7")
    for i,entry in enumerate(entries):
        x=20+(i%4)*232
        y=107+(i//4)*230
        d.rectangle((x-1,y-1,x+224,y+156),outline="#395560",width=1)
        out.alpha_composite(card(entry["ops"]),(x,y))
        header,detail=STAGES[entry["stage"]]
        label((x+8,y+163),header,13,"#dce9db")
        label((x+8,y+184),detail,11,"#82a8a8")
    label((23,83),"ОБЫЧНЫЕ ЭФФЕКТЫ",12,"#8ac5bb")
    label((23,313),"СНИЖЕННЫЕ ЭФФЕКТЫ",12,"#8ac5bb")
    label((23,565),"Тёплая граница врага всегда выше холодной метки. Пунктир — предупреждение, штриховка — опасность.",12,"#c0aa92")
    out.convert("RGB").save(dst,optimize=True)

if __name__=="__main__":
    p=Path(sys.argv[1])
    write(p,p.with_suffix(".png"))
