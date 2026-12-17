#!/usr/bin/env python3
"""Original rigid shield badges; integer RGBA pixel art, no AA or extensions."""
from pathlib import Path
from PIL import Image, ImageDraw
ROOT=Path(__file__).resolve().parent
INK="#191b28"
DEEP="#303343"
STONE="#44606b"
MID="#718994"
BONE="#c4eee8"

def start():
    a=Image.new("RGBA",(24,24))
    return a,ImageDraw.Draw(a)

def finish(im,key):
    im.save(ROOT/(key+".png"),optimize=True)

def earned():
    im,d=start()
    # Uncut open socket, broken along the complete right-hand side.
    p=[(1,10),(4,5),(10,1),(14,2),(17,5),(14,7),(11,6),(6,10),(8,15),
       (12,18),(17,16),(20,18),(15,22),(9,23),(3,19),(1,15)]
    d.polygon(p,fill=INK)
    d.polygon([(2,10),(5,6),(10,2),(15,3),(16,5),(13,6),(10,5),(5,10),(7,16),(12,20),
               (17,17),(18,18),(14,21),(9,21),(4,18)],fill=STONE)
    d.line([(3,10),(6,6),(10,3),(14,4),(15,5)],fill=MID)
    d.line([(4,10),(6,7),(10,4)],fill=BONE)
    d.line([(4,15),(8,19),(11,21)],fill=MID)
    d.line([(5,16),(8,19),(10,20)],fill=BONE)
    d.line([(12,20),(16,18),(17,18)],fill=BONE)
    d.line([(8,10),(9,9),(12,8),(15,11),(13,13),(11,13)],fill=DEEP)
    d.point((16,5),BONE)
    finish(im,"earned")

def banked():
    im,d=start()
    d.polygon([(0,11),(4,6),(7,5),(9,2),(14,1),(20,5),(23,10),(23,15),(18,19),(16,20),(12,23),(7,20),(4,20),(1,16)],fill=INK)
    d.polygon([(2,11),(6,7),(8,7),(10,3),(14,2),(19,6),(22,10),(22,14),(18,18),(15,19),(12,22),(8,19),(5,19),(3,16)],fill="#8b6449")
    d.polygon([(3,11),(7,8),(9,7),(11,4),(14,3),(19,7),(21,11),(19,15),(16,18),(12,20),(8,18),(5,16)],fill="#d09a55")
    d.polygon([(5,11),(9,7),(12,5),(16,7),(19,11),(16,15),(12,18),(8,15)],fill="#f5bd58")
    # Incised stone shape: large dark inset reads independently of gold.
    d.polygon([(7,11),(10,8),(14,8),(17,11),(15,14),(12,16),(9,14)],fill="#654c49")
    d.polygon([(9,11),(11,9),(14,9),(15,11),(13,14),(11,14)],fill=DEEP)
    d.line([(7,8),(10,6),(12,5),(15,6)],fill="#ffe9ac")
    d.line([(18,11),(16,14),(14,15)],fill="#fff1bf")
    d.line([(5,14),(7,16),(10,18),(12,19),(14,18)],fill="#fff1bf")
    d.point((5,11),"#fff1bf")
    d.point((20,13),"#fff1bf")
    d.line([(3,15),(5,16),(6,18),(8,18)],fill="#b08046")
    d.point((20,10),"#ffe9ac")
    finish(im,"banked")

def spent():
    im,d=start()
    # Sharp diagonally opposed chunks: not a radius, arrow or bolt.
    d.polygon([(0,8),(4,4),(8,2),(14,3),(16,5),(12,9),(10,9),(9,12),(6,14),(2,12)],fill=INK)
    d.polygon([(2,8),(5,5),(9,3),(13,4),(14,5),(11,8),(9,8),(8,11),(6,13),(3,11)],fill=STONE)
    d.line([(3,8),(5,6),(9,4),(13,5)],fill=BONE)
    d.line([(5,11),(8,10),(9,8)],fill=MID)
    d.polygon([(23,14),(19,12),(17,12),(14,13),(13,15),(11,16),(8,19),(13,22),(16,23),(20,21),(23,18)],fill=INK)
    d.polygon([(22,15),(19,13),(17,13),(15,14),(14,16),(12,17),(10,19),(13,21),(16,22),(19,20),(22,18)],fill=STONE)
    d.line([(12,18),(15,16),(16,14),(18,14),(21,15)],fill=BONE)
    d.line([(16,21),(19,19),(21,17)],fill=MID)
    finish(im,"spent")

def expired():
    im,d=start()
    # Three flat, blunt stones, deliberately different from the open C or paired split.
    for p,cap in [
       ([(0,17),(2,14),(5,12),(8,13),(9,16),(7,19),(3,20)],[(2,16),(4,14),(7,14)]),
       ([(8,19),(10,16),(13,15),(16,17),(16,20),(13,22),(10,22)],[(10,19),(12,17),(15,18)]),
       ([(16,16),(18,12),(21,11),(23,14),(23,17),(20,19),(17,19)],[(18,15),(19,13),(21,13)]),
    ]:
        d.polygon(p,fill=INK)
        d.polygon(p[1:-1],fill=STONE)
        d.line(cap,fill=BONE)
        d.line([(cap[0][0],cap[0][1]+2),(cap[-1][0],cap[-1][1]+2)],fill=MID)
    finish(im,"expired")

def chips():
    im,d=start()
    for p in [[(0,5),(0,3),(2,2),(3,4)],[(21,2),(22,0),(23,2),(23,3)],[(22,20),(23,19),(23,21)]]:
        d.polygon(p,fill=MID)
    d.point((1,3),BONE)
    d.point((22,2),BONE)
    finish(im,"chips")

if __name__=="__main__":
    for paint in [earned,banked,spent,expired,chips]:
        paint()
