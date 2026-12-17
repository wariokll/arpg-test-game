#!/usr/bin/env python3
"""Headless state + commands to pixel comparison; no native frame or screenshot."""
import json
from pathlib import Path
import runpy
import sys
from PIL import Image, ImageDraw, ImageFont

SHARED = runpy.run_path(str(Path(__file__).with_name("render-thread-cue-proof.py")))
QUARRY = SHARED["QUARRY"]
SIZE = SHARED["SZ"]
tex = SHARED["tex"]
coverage = SHARED["coverage"]
luminosity = SHARED["luminosity"]
ACT = {
    "earned": ("01  ЗАРАБОТАН", "После удачного парирования"),
    "banked": ("02  В БАНКЕ", "Золото только пока долг хранится"),
    "spent": ("03  ПОТРАЧЕН", "Две острые половины"),
    "expired": ("04  ИСТЁК", "Три плоских обломка"),
}

def frame(ops, hero=False):
    stage=Image.new("RGBA",SIZE,"#21323c")
    for x in range(10):
        for y in range(8):
            stage.alpha_composite(tex(QUARRY/f"slab_{(x*17+y*19+x*y)%6}.png",(88,56),(255,255,255,255)),
                                  (x*44-y*44-36,(x+y)*22-70))
    stage.alpha_composite(tex(QUARRY/"bench.png",(205,107),(235,244,247,255)),(22,49))
    if hero:
        stage.alpha_composite(tex(QUARRY/"characters/guardian.png",(96,96),(255,255,255,255)),(18,29))
    for op in ops:
        color=tuple(round(x*255) for x in op["color"])
        if op["type"]=="sprite":
            left,top,w,h=map(round,op["rect"])
            exclude=tuple(tuple(map(int,xy)) for xy in op.get("omit",[]))
            badge=tex(QUARRY/"debt_cues"/(op["key"]+".png"),(w,h),color,exclude)
            stage.alpha_composite(badge,(left,top))
        else:
            layer=Image.new("RGBA",SIZE)
            d=ImageDraw.Draw(layer)
            coords=[tuple(map(round,p)) for p in op["points"]]
            if op["type"]=="line":
                d.line(coords,fill=color,width=max(1,round(op["width"])),joint="curve")
            else:
                d.polygon(coords,fill=color)
            stage.alpha_composite(layer)
    return stage

def verify(c, bare):
    reference=frame(c["zone"])
    test=frame(c["ops"]+c["zone"])
    raw=frame(c["raw"])
    strokes=coverage(c["zone"],"line")
    floor=coverage(c["zone"],"fill")
    high=crossed=changed=0
    for x in range(SIZE[0]):
        for y in range(SIZE[1]):
            a=reference.getpixel((x,y))
            b=test.getpixel((x,y))
            if strokes.getpixel((x,y)):
                crossed+=raw.getpixel((x,y))!=bare.getpixel((x,y))
                changed+=a!=b
            elif floor.getpixel((x,y)) and a!=b:
                high+=(luminosity(b)+0.05)/(luminosity(a)+0.05)>=3.0
    return high,crossed,changed

def make(source):
    data=json.loads(source.read_text(encoding="utf-8"))
    standard=frame([])
    fill_count=[]
    intersection=changed=0
    for c in data["samples"]:
        high,crossed,shifts=verify(c,standard)
        if c["kind"]=="fill":
            fill_count.append(high)
            print(f"{c['name']}: {high}px ≥3:1")
        intersection+=crossed
        changed+=shifts
    assert len(fill_count)==32 and len(data["samples"])==64
    assert intersection>0 and changed==0, (intersection,changed)
    assert min(fill_count)>=12, ("contrast against composited field",min(fill_count))
    print(f"STONE DEBT RASTER PASS cases=64 min_fill_contrast_px={min(fill_count)} hazard_overlap_px={intersection} hazard_changed_px={changed}")
    canvas=Image.new("RGBA",(960,590),"#122029")
    d=ImageDraw.Draw(canvas)
    def label(at,s,size,c):
        d.text(at,s,font=ImageFont.truetype("DejaVuSans.ttf",size),fill=c)
    label((22,15),"КАРЬЕР  /  КАМЕННЫЙ ДОЛГ",24,"#e6ebe2")
    label((22,50),"Пиксельная реконструкция принятых состояний · не кадр игры",13,"#90aaaf")
    for i,c in enumerate(data["cards"]):
        col=i%4
        row=i//4
        x,y=21+232*col,108+230*row
        d.rectangle((x-1,y-1,x+224,y+156),outline="#47515b",width=1)
        canvas.alpha_composite(frame(c["ops"],hero=True),(x,y))
        heading,description=ACT[c["stage"]]
        tint="#ffdc98" if c["stage"]=="banked" else "#dee9e4"
        label((x+8,y+164),heading,13,tint)
        label((x+8,y+185),description,11,"#9caeb0")
    label((22,83),"ОБЫЧНЫЕ ЭФФЕКТЫ",12,"#a2bec0")
    label((22,313),"СНИЖЕННЫЕ ЭФФЕКТЫ",12,"#a2bec0")
    label((22,563),"Этот знак показывает только принятое состояние Стража. Тёплые границы угрозы босса неизменны.",12,"#c0aa92")
    canvas.convert("RGB").save(source.with_suffix(".png"),optimize=True)

if __name__=="__main__":
    make(Path(sys.argv[1]))
