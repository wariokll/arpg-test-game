#!/usr/bin/env python3
"""Paint one binary-alpha atlas. Props are authored on integer grids, not resampled."""
from pathlib import Path
from math import hypot
from PIL import Image, ImageDraw

OUT=Path(__file__).with_name("traps-and-wards.png")
W,H=32,24
PITCH=(34,26)
FACES=((0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0),(-1,-1))
INK="#18202b"
BONE="#e2e3ee"

def cell():
    c=Image.new("RGBA",(W,H))
    return c,ImageDraw.Draw(c)

def trail(stage):
    c,d=cell()
    # Hinged cast-metal stamp shoes with mechanical bars, not natural footprints.
    shoes=[
      [(2,15),(4,12),(7,10),(11,10),(14,12),(14,15),(12,18),(7,19),(3,18)],
      [(15,10),(18,7),(22,5),(26,5),(29,7),(29,10),(26,13),(21,14),(17,13)],
    ]
    for i, shape in enumerate(shoes):
        if stage==3:
            x,y=(9,17) if i==0 else (22,10)
            d.polygon([(x-5,y),(x-2,y-4),(x+3,y-3),(x+5,y),(x+1,y+3),(x-3,y+2)],fill=INK)
            d.line([(x-3,y-1),(x-1,y-2),(x+2,y-2),(x+3,y-1)],fill=BONE,width=1)
            continue
        if stage==2 and i==1:
            d.polygon([(19,11),(21,9),(25,7),(27,8),(25,11),(22,13)],fill=INK)
            d.line([(21,11),(23,9),(26,8)],fill="#d7d4f0")
            continue
        d.polygon(shape,fill=INK)
        x,y=(4,15) if i==0 else (17,10)
        d.polygon([(x,y),(x+3,y-3),(x+8,y-4),(x+9,y-2),(x+7,y+2),(x+3,y+3),(x,y+2)],fill="#686389")
        d.line([(x+1,y-1),(x+3,y-3),(x+7,y-3)],fill="#a89cc2")
        # Asymmetric white stamp bars read even at zero saturation.
        d.line([(x+2,y+1),(x+7,y-1)],fill=BONE,width=1)
        d.line([(x+4,y+2),(x+7,y+1)],fill="#c5c1dd",width=1)
        d.point((x+5,y-2),"#efe8fb")
        if stage==1:
            d.polygon([(x+1,y+4),(x+2,y+2),(x+4,y+3),(x+5,y+5),(x+3,y+6)],fill=INK)
            d.line([(x+2,y+4),(x+3,y+5),(x+4,y+4)],fill="#b9a6df")
    if stage<2:
        # Uneven rivet points hint at a discarded device; never a perimeter.
        if stage==1:
            d.line([(9,14),(13,10),(16,9),(19,9)],fill=INK,width=3)
            d.line([(9,14),(13,10),(16,9),(19,9)],fill="#ac98cb",width=1)
        else:
            d.line([(11,14),(14,11),(18,9)],fill="#544d70",width=2)
        d.rectangle((13,10,14,11),fill=BONE)
        d.rectangle((17,10,18,11),fill="#a89acc")
    if stage==2:
        d.line([(15,16),(16,14),(20,14)],fill=BONE)
        d.point((9,19),"#a89cc2")
    if stage==3:
        d.point((15,15),"#937ea8")
    return c

def unit(x,y):
    norm=hypot(x,y)
    return (x/norm,y/norm)

def iso(x,y):
    return unit(x-y,(x+y)/2)

def ward(direction,stage):
    c,d=cell()
    x,y=direction
    sx,sy=iso(-y,x)
    nx,ny=iso(x,y)
    def p(side,face,height=0):
        return round(16+side*sx+face*nx),round(15+side*sy+face*ny-height)
    def area(points,color):
        d.polygon([p(*x) for x in points],fill=color)
    def stroke(points,color):
        d.line([p(*x) for x in points],fill=color)
    # Do not mirror an arrow. Two stepped teeth live exclusively on the
    # accepted front face; back has only the horizontal stone rail.
    area([(-10,-3), (10,-3), (12,0),(12,2),(-12,2),(-12,0)],INK)
    section=[-6,1,7] if stage in (0,1) else [-7,5] if stage==2 else [-7,1,8]
    for i,s in enumerate(section):
        height=([3,4,3] if stage==0 else [7,9,8] if stage==1 else [2,5] if stage==2 else [0,1,0])[i]
        area([(s-3,-2),(s+3,-2),(s+3,1),(s+5,3),(s+1,6),(s-3,3)],INK)
        area([(s-3,-2),(s+3,-2),(s+3,-2,height),(s+1,-2,height+2),(s-2,-2,height+1),(s-3,-2,height)],INK)
        area([(s-2,-1),(s+2,-1),(s+2,-1,height),(s+1,-1,height+1),(s-2,-1,height-1)],"#696e7f")
        if height>1:
            stroke([(s-2,-1,height-1),(s,-1,height),(s+2,-1,height)],BONE)
        if stage<2:
            lift=2 if stage==1 else 0
            area([(s-2,0),(s+2,0),(s+3,3),(s+1,5),(s-2,3)],"#515768")
            stroke([(s-2,1,lift),(s,3,lift),(s+1,4,lift)],"#ded4dc")
            d.point(p(s+1,5),BONE)
        elif stage==2:
            stroke([(s-2,0,height),(s,2,height//2),(s+3,2)],BONE)
        else:
            stroke([(s-2,0),(s+1,2),(s+2,3)],BONE)
    if stage==1:
        stroke([(-9,-1),(-6,1),(-6,4)],"#a3a3ba")
        stroke([(8,1),(8,4),(11,5)],BONE)
    if stage in (2,3):
        d.point(p(5,7),"#8e909e")
    return c

def flecks(ward_style):
    c,d=cell()
    col="#9195ab" if ward_style else "#a897ce"
    for x,y in [(3,5),(27,3),(28,19)]:
        d.polygon([(x-1,y),(x,y-1),(x+1,y),(x,y+1)],fill=col)
    return c

def main():
    atlas=Image.new("RGBA",(PITCH[0]*4,PITCH[1]*10))
    def put(im,col,row):
        atlas.alpha_composite(im,(col*PITCH[0]+1,row*PITCH[1]+1))
    for s in range(4):
        put(trail(s),s,0)
        for row,face in enumerate(FACES,1):
            put(ward(face,s),s,row)
    put(flecks(False),0,9)
    put(flecks(True),1,9)
    atlas.save(OUT,optimize=True)

if __name__=="__main__":
    main()
