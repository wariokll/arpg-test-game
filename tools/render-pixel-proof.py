#!/usr/bin/env python3
"""Reconstruct a captured Godot camera command stream with nearest PNGs.
Not a native runtime screenshot; Pillow supplies its own line and text rendering.
"""
import argparse
import json
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1] / "game"

def rgba(values):
    return tuple(round(c * 255) for c in values)

@lru_cache(maxsize=512)
def bitmap(path, width, height, color):
    im = Image.open(ROOT / path).convert("RGBA")
    if color != (255,)*4:
        im = Image.merge("RGBA", [ch.point([round(x*c/255) for x in range(256)])
                                   for ch,c in zip(im.split(), color)])
    return im.resize((max(1,width),max(1,height)), Image.Resampling.NEAREST)

def composite(path, target):
    data = json.loads(path.read_text(encoding="utf-8"))
    x,y,w,h = map(round,data["arena"])
    play = Image.new("RGBA", (w,h), "#15212c")
    for op in data["ops"]:
        col = rgba(op["color"])
        if op["type"] == "sprite":
            left,top,dw,dh = op["rect"]
            p = (round(left),round(top))
            tex = bitmap(op["path"],round(left+dw)-p[0],round(top+dh)-p[1],col)
            play.alpha_composite(tex,p)
        else:
            layer = Image.new("RGBA", play.size)
            d = ImageDraw.Draw(layer)
            pts = [tuple(map(round,p)) for p in op["points"]]
            if op["type"] == "line":
                d.line(pts,col,width=max(1,round(op["width"])),joint="curve")
            else:
                d.polygon(pts,fill=col)
            play.alpha_composite(layer)
    capture = Image.new("RGBA",tuple(data["size"]),"#132024")
    capture.alpha_composite(play,(x,y))
    ui = ImageDraw.Draw(capture)
    for i,r in enumerate(data["bars"]):
        l,t,w,h = map(round,r["rect"])
        ui.rectangle((l,t,l+w,t+h),fill="#233944")
        ui.rectangle((l,t,l+round(w*r["fraction"]),t+h),fill=("#77cbb7" if not i else "#ca795e"))
    for i,r in enumerate(data["hud"]):
        l,t,w,h = map(round,r["rect"])
        size = 18 if i<2 else 12 if i==2 else 15
        font = ImageFont.truetype("DejaVuSans.ttf", size)
        if i>=3:
            ui.rectangle((l,t,l+w,t+h),fill="#21313d" if r["disabled"] else "#31454e")
            l+=8; t+=8
        ui.text((l,t),r["text"],font=font,fill="#b3c8c3" if r["disabled"] else "#e6eddf",spacing=1)
    x,y,w,h = map(round,data["arena"])
    tag = "РАСТРОВАЯ РЕКОНСТРУКЦИЯ КАДРА · НЕ НАТИВНЫЙ СКРИНШОТ"
    font = ImageFont.truetype("DejaVuSans.ttf", 10)
    ui.rectangle((x+5,y+5,x+360,y+23),fill="#14242e")
    ui.text((x+11,y+7),tag,font=font,fill="#b8ccbd")
    capture.convert("RGB").save(target, optimize=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("captures",nargs="+",type=Path)
    args=parser.parse_args()
    for src in args.captures:
        composite(src,src.with_suffix(".png"))
