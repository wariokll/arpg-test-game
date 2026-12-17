#!/usr/bin/env python3
"""Paint the tiny indexed quarry canvases. Native integer marks only; no AA/resampling.
Pillow is for source regeneration only; Godot ships the checked-in PNGs.
"""
from pathlib import Path
from random import Random
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent

def canvas(w, h):
    im = Image.new("RGBA", (w, h))
    return im, ImageDraw.Draw(im)

def paint(im, key):
    im.save(ROOT / (key + ".png"), optimize=True)

def slab(number):
    r = Random(37 + number * 193)
    im, d = canvas(64, 41)
    base = ("#273b43", "#283941", "#2c4249", "#273841", "#294049", "#2e4349")[number % 6]
    rim = ("#394e53", "#334953", "#3b5359")[number % 3]
    dark = "#1b2d37"
    def iso(u, v):
        return (31+u-v, (u+v)//2)
    def patch(points, color):
        d.polygon([iso(x, y) for x, y in points], fill=color)
    d.polygon([(0, 16), (31, 31), (63, 16), (63, 22), (57, 26), (53, 27),
               (49, 30), (36, 36), (31, 40), (23, 35), (11, 30), (0, 23)], fill="#14252e")
    d.polygon([(31,31),(63,16),(63,21),(56,25),(55,24),(45,31),(38,33),(31,38)], fill="#21353b")
    d.polygon([(0,16),(31,31),(31,37),(19,30),(17,29),(16,29),(3,23),(0,21)], fill="#293940")
    d.polygon([(0,16),(31,0),(63,16),(31,32)], fill=dark)
    patch([(1,1),(31,1),(31,30),(1,30)], base)
    patch([(1,1),(16,1),(16,2),(24,2),(24,3),(6,3),(6,4),(2,4),(2,12),(1,15)], rim)
    # Angled layers split large uniform areas; fewer one-pixel flecks than broad chips.
    for j in range(4):
        x = r.randint(4, 24); y = r.randint(5, 25)
        w = min(29-x,r.randint(6,13)); h = r.randint(2,4)
        patch([(x,y),(x+w,y),(x+w,y+1),(x+w-2,y+2),(x+2,y+h),(x,y+h)],
              ("#334b53","#31484e","#22333c","#354b51")[(j+number)%4])
    for j in range(10):
        u = r.randint(3,29); v = r.randint(3,28)
        x,y = iso(u,v)
        d.line([(x,y),(x+r.choice([1,1,2]),y)],fill=r.choice(["#405455","#324950","#1f333a"]),width=1)
    for j in range(4):
        x = 7 + j*11 + r.randrange(4)
        y = 16 + min(x,63-x)//2
        d.point((x,y),"#59716d" if j==1 else "#365057")
    if number in (6,7):
        # Mineral residue, not a hazard. Short, irregular corner veins at half peak brightness.
        line = [(6,19),(11,19),(13,17),(17,17),(20,15),(24,15)] if number==6 else [(43,23),(39,22),(39,20),(35,18),(33,16),(27,15)]
        d.line(line,fill="#322a2a",width=4)
        d.line(line,fill="#744939",width=2)
        d.line(line[1:5],fill="#9e5e32",width=1)
        for (x,y) in line[2:4]:
            d.point((x,y),"#ba7840")
    paint(im,f"slab_{number}")

def crystals():
    im,d = canvas(40,48)
    d.polygon([(2,36),(7,33),(13,33),(21,29),(35,32),(39,37),(28,44),(13,45),(5,41)],fill="#12282f")
    # Forward lights are smaller than the grounded glass and backwash.
    for hull, shade, face, lip in [
        ([(11,36),(12,18),(17,5),(23,10),(24,22),(20,34),(16,39)],"#175467","#368896","#66c7bd"),
        ([(22,37),(22,23),(29,16),(35,22),(33,32),(26,41)],"#154356","#2d6d82","#59a8a8"),
        ([(3,39),(4,27),(9,22),(15,29),(13,40),(8,43)],"#1b485d","#297181","#4dadac"),
    ]:
        d.polygon(hull,fill=shade)
        d.polygon([hull[0],hull[1],hull[2],hull[3],hull[4],hull[-1]],fill=face)
        d.line(hull[1:4],fill=lip,width=1)
        for x,y in [hull[2],hull[3]]:
            d.line([(x,y+1),(x,y+3)],fill=lip)
    d.line([(25,36),(31,34),(35,34)],fill="#416468")
    d.rectangle((4,42,10,44),fill="#273d45")
    d.point((20,40),"#77b8ad")
    paint(im,"crystals")

def wreck():
    im,d = canvas(64,44)
    d.polygon([(0,25),(33,12),(62,24),(63,33),(33,43),(8,36)],fill="#18262c")
    # Disabled hoist skids and short wood grain runs.
    for x,y in [(5,28),(11,31),(17,34),(23,37)]:
        d.polygon([(x,y),(x+32,y-16),(x+38,y-13),(x+5,y+4)], fill="#342b2b")
        d.line([(x,y),(x+31,y-15),(x+36,y-13)],fill="#694234",width=2)
        d.line([(x+10,y-4),(x+18,y-8)],fill="#97633f")
        d.point((x+20,y-9),"#aa7046")
    d.line([(4,23),(29,11),(33,12),(39,10)],fill="#476164",width=2)
    d.line([(47,26),(54,21),(61,24)],fill="#536c69",width=1)
    d.polygon([(32,18),(33,7),(38,4),(42,5),(43,16),(38,21)],fill="#1e343d")
    d.line([(33,8),(39,5),(42,6),(42,12)],fill="#45616a",width=2)
    d.polygon([(22,20),(30,16),(35,17),(34,22),(25,25)],fill="#533a32")
    d.point((31,17),"#b88557")
    paint(im,"wreck")

def rocks():
    im,d = canvas(48,40)
    d.polygon([(1,27),(13,21),(28,24),(46,31),(39,38),(13,39),(5,35)],fill="#182a32")
    for p in [[(8,30),(14,13),(21,9),(27,21),(24,34),(15,37)],
              [(26,34),(31,21),(36,18),(44,24),(45,32),(37,36)],
              [(3,34),(5,24),(12,22),(16,31),(13,37),(6,38)]]:
        d.polygon(p,fill="#293f46")
        d.polygon([p[0],p[1],p[2],p[3],p[4]],fill="#405759")
        d.line(p[1:4],fill="#5c6961")
    paint(im,"rocks")

def cavern():
    im,d = canvas(320,192)
    for y in range(192):
        for cap,col in [(22,"#31444b"),(51,"#293a45"),(72,"#233742"),(111,"#1f303b"),(165,"#172935"),(193,"#14242d")]:
            if y<cap:
                d.line([(0,y),(319,y)],fill=col)
                break
    r=Random(705)
    for i, (seed_y,color) in enumerate([(7,"#273d46"),(28,"#233743"),(46,"#20343f"),(68,"#1b303b"),
                                       (88,"#192a35"),(114,"#172630"),(138,"#14242f"),(162,"#11212b")]):
        pts=[]
        for x in range(0,345,12):
            y = seed_y + (min(x,320-x)//4 if i<4 else min(x,320-x)//6)+r.randrange(10)
            pts+=[(x,y),(x+9,y)]
        d.polygon([*pts,(345,192),(0,192)],fill=color)
        if i in [2,4,6]:
            for x,y in pts[1:-2:4]:
                d.line([(x,y+1),(x+7,y+3),(x+12,y+3)],fill="#2a3b40")
    for x,y in [(16,39),(65,55),(254,57),(303,36)]:
        d.polygon([(x,y),(x+1,y-18),(x+3,y-19),(x+5,y+1),(x+3,y+2),(x+2,y-11),(x+2,y+1)],fill="#142a34")
        d.point((x+3,y-19),"#4b5860")
    d.line([(0,15),(19,20),(29,27),(51,31),(68,36),(104,23)],fill="#172c35")
    d.line([(238,29),(257,39),(278,32),(303,17),(319,14)],fill="#172c35")
    paint(im,"cavern")

def bench():
    """The worked central stone slab, chipped inside the surrounding old tile bench."""
    im,d=canvas(216,112)
    broken=[(1,56),(19,48),(24,41),(48,31),(49,26),(76,15),(82,11),(102,2),(113,3),
            (128,9),(138,9),(146,16),(173,25),(175,30),(195,39),(195,45),(213,53),
            (212,61),(194,69),(182,70),(173,80),(148,89),(139,96),(120,106),(94,109),
            (74,100),(72,95),(55,93),(43,81),(30,80),(22,73),(6,67)]
    d.polygon(broken,fill="#1c3038")
    d.polygon([(4,55),(33,40),(44,37),(49,30),(66,25),(82,15),(103,4),(115,5),
               (144,19),(178,32),(190,43),(209,56),(198,60),(180,67),(172,75),
               (151,83),(137,92),(115,99),(98,104),(76,98),(69,91),(56,88),
               (42,77),(28,75),(22,68),(5,63)], fill="#344b52")
    d.polygon([(17,54),(36,43),(54,40),(67,29),(84,22),(105,10),(131,16),(158,29),
               (170,42),(199,52),(182,61),(171,66),(150,73),(138,82),(112,92),
               (97,95),(68,87),(53,77),(37,75),(44,67)], fill="#384d54")
    # Broad stone stains and hewn shelves; no circle, border light, or artificial "safe" border.
    d.polygon([(11,57),(33,51),(47,57),(44,67),(56,73),(70,80),(67,87),(48,82),(25,70)],fill="#2d444e")
    d.polygon([(72,29),(82,19),(103,7),(119,8),(116,15),(96,23),(91,28)],fill="#415357")
    d.polygon([(140,27),(155,25),(171,33),(177,40),(166,42),(154,37),(145,37)],fill="#40565b")
    d.polygon([(169,63),(181,58),(199,54),(205,57),(182,68),(174,76),(150,85),(143,88),
               (123,90),(130,86),(146,80),(150,75)],fill="#2e444d")
    d.polygon([(73,73),(101,77),(118,75),(127,78),(120,84),(99,89),(80,83)],fill="#314750")
    d.line([(10,60),(23,64),(27,70),(40,72),(52,82),(61,83),(70,88)], fill="#506469")
    d.line([(28,47),(38,42),(53,38),(62,31),(75,27)], fill="#4d6266")
    d.line([(119,101),(132,94),(145,92),(151,86),(169,79),(177,72)], fill="#486064")
    d.line([(164,28),(176,35),(190,41),(194,46),(205,51)], fill="#4d6266")
    for x,y,w in [(82,35,7),(108,36,4),(92,45,6),(131,47,8),(76,59,5),(110,62,3),
                  (135,55,6),(169,50,5),(91,76,5),(58,47,5),(149,63,5),(98,59,4),
                  (113,20,4),(70,52,4),(89,65,3),(149,48,6),(32,57,4)]:
        d.line([(x,y),(x+w,y-1)],fill="#41545a")
    for x,y in [(20,53),(59,41),(83,20),(144,27),(187,53),(165,69),(133,79),(97,91),(68,82),(47,72)]:
        d.rectangle((x,y,x+2,y),fill="#58686b")
    paint(im,"bench")

def furnace():
    im,d=canvas(70,56)
    d.polygon([(1,39),(13,32),(23,26),(55,28),(67,37),(69,43),(58,52),(34,55),(21,52),(7,48)],fill="#152731")
    d.polygon([(12,38),(22,31),(33,35),(30,47),(20,51),(7,47)],fill="#47332e")
    d.polygon([(19,38),(26,33),(30,37),(27,43),(17,45)],fill="#935a3a")
    d.polygon([(28,41),(26,29),(34,12),(48,6),(61,14),(63,28),(58,44),(44,51)],fill="#20363e")
    d.polygon([(29,24),(34,13),(48,7),(60,15),(55,23),(47,24),(45,31),(33,34)],fill="#425549")
    d.polygon([(34,13),(48,7),(57,13),(53,17),(44,15),(39,19),(31,22)],fill="#64736a")
    d.polygon([(29,31),(34,23),(46,24),(48,31),(43,42),(32,44)],fill="#492e2d")
    d.polygon([(33,31),(37,26),(44,27),(44,33),(40,38),(33,40)],fill="#a55e37")
    d.polygon([(35,32),(38,28),(43,28),(41,34),(37,37),(33,37)],fill="#e2934f")
    d.line([(35,34),(38,30),(40,30)],fill="#f4b96c")
    d.polygon([(48,31),(58,26),(60,28),(57,40),(48,47),(44,45)],fill="#2b423e")
    d.line([(8,45),(14,45),(18,41),(22,41),(26,39),(29,39)],fill="#704332",width=2)
    for p in [(9,45),(16,44),(21,42),(26,40),(31,41),(24,43)]:
        d.point(p,"#c87c44")
    paint(im,"furnace")

def fissure():
    im,d=canvas(94,42)
    parent=[(2,32),(12,32),(17,29),(25,30),(32,26),(38,26),(44,21),(50,21),(59,16),
            (65,16),(71,12),(79,13),(87,8),(92,8),(89,12),(80,18),(70,18),(61,22),
            (56,22),(46,28),(39,28),(33,31),(25,34),(15,34),(7,37)]
    d.polygon(parent,fill="#25343c")
    d.line([(3,33),(12,33),(17,31),(27,31),(34,27),(43,26),(49,22),(54,21),(59,18),
            (65,18),(72,14),(80,15),(87,10),(91,10)],fill="#50342f",width=4)
    d.line([(10,33),(18,32),(25,32),(33,28),(42,27),(49,23),(55,22),(60,19),(65,19),
            (72,15),(77,16),(82,14)],fill="#a65d34",width=2)
    d.line([(29,30),(34,28),(42,27),(46,25),(49,23)],fill="#dc8f4c",width=1)
    d.line([(62,19),(66,19),(73,15),(77,16)],fill="#d88747",width=1)
    for p in [(33,29),(35,28),(46,25),(63,19),(73,15),(74,15)]:
        d.point(p,"#edaa65")
    d.line([(50,22),(46,20),(45,18),(39,16),(35,16)],fill="#6a4537",width=1)
    d.line([(66,19),(65,22),(60,24),(59,26),(54,28)],fill="#8c563c",width=1)
    d.line([(26,32),(29,35),(32,35),(32,38),(35,40)],fill="#664638",width=1)
    paint(im,"fissure")

def sparks(k, heated):
    """One compact core, then six discrete cluster trails. No broad additive flash."""
    im,d=canvas(44,44)
    m=(["#522e2a","#9e552e","#e98d58","#ffe1a2"] if heated else
       ["#18343e","#286875","#64bda2","#d5f6cc"])
    for ix,((x,y),(dx,dy)) in enumerate([((19,19),(-2,-3)),((19,21),(-4,-1)),
            ((18,22),(-3,1)),((25,19),(3,-2)),((23,19),(1,-4)),((25,22),(3,1)),((22,23),(1,2))]):
        if k==2 and ix%2:
            continue
        x += dx*(k+1); y += dy*(k+1)
        d.line([(x,y),(x+dx,y+dy)],fill=m[0],width=3 if k==0 else 2)
        d.line([(x,y),(x+dx,y+dy)],fill=m[1],width=2 if k<2 else 1)
        if k<2:
            u,v=x+dx,y+dy
            d.rectangle((u,v,u+1,v+(ix%2)),fill=m[3 if k==0 else 2])
    if k==0:
        d.polygon([(17,22),(19,19),(21,19),(22,16),(24,19),(27,20),
                   (26,23),(22,24),(20,27),(19,24),(16,24)],fill=m[0])
        d.polygon([(18,22),(21,20),(22,17),(24,20),(26,21),(22,23),(20,25),(20,23)],fill=m[2])
        d.line([(21,22),(22,19),(23,21),(24,21)],fill=m[3])
    paint(im,("hurt_" if heated else "hit_")+str(k))

if __name__=="__main__":
    for n in range(8):
        slab(n)
    crystals()
    rocks()
    wreck()
    cavern()
    bench()
    furnace()
    fissure()
    for heated in [False,True]:
        for k in range(3):
            sparks(k,heated)
