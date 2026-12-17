#!/usr/bin/env python3
"""Original binary-alpha pixel glyphs for the return-thread presentation study."""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent
PALETTE = {".": (0,0,0,0), "x": "#142831", "s": "#284453", "f": "#486875",
           "t": "#6395a5", "c": "#87bbb9", "L": "#a3cebe", "m": "#497184", "P": "#c4efe8"}

def raster(name, grid):
    assert len(set(map(len,grid)))==1, (name,list(map(len,grid)))
    image = Image.new("RGBA",(len(grid[0]),len(grid)))
    for y,line in enumerate(grid):
        for x,k in enumerate(line):
            color=PALETTE[k]
            image.putpixel((x,y),color if not isinstance(color,str) else tuple(bytes.fromhex(color[1:]))+(255,))
    image.save(ROOT/(name+".png"),optimize=True)

# y=12 is the ground contact; common pin guarantees exact overlays at each state.
PLANT = [
    "......................",
    "......................",
    ".....xx...............",
    "....xPtx..............",
    "....xPtx.....xxx......",
    ".....xPx....xstPx.....",
    ".....xPx...xPx..Px....",
    ".....xPx...xs...Psx...",
    ".....xsx....xPPfsx....",
    "....xxssxx..xxssx.....",
    "..xxxPffsxxxsssxx.....",
    ".xssPxxxstfssx........",
    ".xssx...xxssx.........",
    "..xx..................",
    "......................",
    "......................",
]
READY = [
    "......................",
    "......................",
    ".....xx.......xx......",
    "....xctx.....xctx.....",
    "....xLtx.....xLtx.....",
    ".....xsx.....xfx......",
    ".....xctxxxxxctx......",
    ".....xsxcccctxx.......",
    ".....xsxxfxsxsx.......",
    "....xxssxx..xsxx......",
    "..xxxtcfsxxxxsffxx....",
    ".xsssxxxscLctfsssx....",
    ".xssx....xxfssxxx.....",
    "..xx..................",
    "......................",
    "......................",
]
ARRIVAL = [
    "......................",
    "......................",
    "......................",
    ".....f...........f....",
    ".....tc........ct.....",
    "......cL......Lc......",
    "........xx..xx........",
    "........xcttcx........",
    ".........xLLx.........",
    ".........xctx.........",
    ".......xxfsfxx........",
    ".....xxfsscssfx.......",
    ".....xssx.xxssx.......",
    "......xx...xxx........",
    "......................",
    "......................",
]
EXPIRED = [
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    ".....xx..........xx...",
    "....xPmxxxx....xxPPx..",
    "....xssPPfx...xPPfx...",
    ".....xxssPxx.xxPsx....",
    ".......xxsxx.xxxx.....",
    ".........xx...........",
    "......................",
    "......................",
]
FRAY = [
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......................",
    "......xx........xx....",
    ".....xPPxx....xxPx....",
    "......xxx.....xPsx....",
    "...............xx.....",
    "......................",
    "......................",
    "......................",
]
STITCH = ["........","........","...s....","..tct...","...s....","........","........","........"]

if __name__ == "__main__":
    for slug, art in [("planted",PLANT),("ready",READY),("arrival",ARRIVAL),
                      ("expired",EXPIRED),("fray",FRAY),("stitch",STITCH)]:
        raster(slug,art)
