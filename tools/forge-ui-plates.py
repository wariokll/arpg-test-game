#!/usr/bin/env python3
"""Construct four original, small indexed landscape illustrations for the quarry desk."""
from pathlib import Path
from PIL import Image, ImageDraw
OUT=Path(__file__).resolve().parents[1]/'game/ui/quarry/plates'
P=['#151c2a','#202939','#2c3c4d','#395162','#527174','#152331','#253947','#38535b','#bb8354','#f2ad61','#ffda86','#9edfd1','#679faa','#2d4350','#18232c','#e37f51']
def paint(kind):
    im=Image.new('P',(96,104));table=[int(c[i:i+2],16) for c in P for i in [1,3,5]];im.putpalette(table+[0]*(768-len(table)))
    d=ImageDraw.Draw(im); poly=lambda pts,fill:d.polygon(pts,fill=fill)
    for y,c in [(0,1),(24,2),(39,3)]:d.rectangle((0,y,95,103),fill=c)
    d.rectangle((68,11,77,18),fill=9); d.rectangle((70,9,75,20),fill=9);d.rectangle((68,16,75,17),fill=8)
    for x,y in [(8,16),(15,19),(45,12),(35,18),(82,22),(57,8)]:d.point((x,y),fill=12)
    poly([(0,41),(8,35),(17,36),(29,27),(44,40),(54,34),(68,36),(82,27),(95,33),(95,103),(0,103)],3)
    poly([(0,43),(10,46),(24,37),(31,38),(46,48),(61,42),(79,42),(93,34),(95,35),(95,103),(0,103)],2)
    poly([(0,57),(15,51),(31,50),(56,60),(81,53),(95,50),(95,103),(0,103)],5)
    poly([(0,65),(32,50),(62,53),(95,68),(95,85),(49,101),(0,79)],7)
    poly([(0,71),(27,80),(45,87),(95,69),(95,80),(46,102),(0,85)],6)
    poly([(0,77),(47,94),(95,75),(95,81),(46,103),(0,86)],2)
    for i in range(10):
        xx=(11+i*23)%94;yy=64+(i*7)%12
        d.line((xx,yy,xx+4,yy-1),fill=4)
    if kind=='camp':
        # Canvas tent with an open, backlit slit and an isolated field lamp.
        poly([(16,64),(31,41),(46,46),(58,67),(41,75)],6)
        poly([(16,64),(31,41),(42,71),(37,73)],8)
        poly([(31,41),(47,46),(59,67),(41,71)],9)
        poly([(26,66),(31,52),(37,70)],0)
        d.line((32,43,43,69),fill=10,width=2)
        d.line((40,72,65,66),fill=4);d.line((50,48,64,68),fill=4)
        d.rectangle((70,55,72,71),fill=0);d.rectangle((68,53,75,58),fill=8);d.rectangle((69,53,73,56),fill=10)
        d.line((67,72,73,72),fill=8); d.line((20,64,14,70),fill=8)
    if kind=='route':
        # Zigzag suspended crossing; its orientation differs from the camp.
        poly([(0,67),(29,52),(56,59),(95,43),(95,54),(62,73),(34,64),(0,83)],1)
        for i in range(19):
            x=8+i*4;y=74-(i*2 if i<8 else (15+(i-8)))
            d.line((x,y,x+7,y+3),fill=9 if i%4==0 else 8,width=2)
        for x,y in [(9,72),(32,61),(56,53),(79,47)]:d.line((x,y-8,x,y+3),fill=6,width=2)
        d.line([(9,63),(32,52),(56,44),(79,38)],fill=12)
        d.line([(18,74),(41,63),(65,55),(85,48)],fill=8)
    if kind=='seal':
        # A relic hanging between high, broken stones.
        poly([(16,64),(20,38),(27,35),(32,57),(29,72)],2); poly([(20,38),(27,35),(25,65),(21,68)],4)
        poly([(68,60),(66,28),(72,22),(78,30),(82,65),(74,69)],1);poly([(69,29),(72,24),(76,62),(73,64)],4)
        for off,col in [(13,8),(10,9),(6,10),(3,11)]:poly([(48,37-off),(48+off,37),(48,37+off),(48-off,37)],col)
        d.line((47,54,49,60),fill=12);d.line((43,68,54,67),fill=10)
    if kind=='gate':
        poly([(23,66),(24,40),(36,24),(52,22),(66,32),(70,60),(61,66),(57,42),(51,33),(43,34),(33,46),(32,69)],2)
        d.line([(24,62),(27,41),(38,27),(51,25),(62,33)],fill=4,width=3)
        d.line([(34,65),(35,46),(43,36),(51,35),(56,40)],fill=9,width=2)
        poly([(44,64),(48,45),(51,64),(58,71),(47,74),(37,70)],8); d.line((48,51,48,64),fill=10,width=2)
    return im
for k in ('camp','route','seal','gate'):
    paint(k).save(OUT/(k+'.png'),optimize=True)
