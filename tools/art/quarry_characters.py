"""Original hand-plotted, native-resolution Quarry combat sprites (Pillow).
Run from any path: python tools/art/quarry_characters.py [--proof /tmp/contact.png]
No external asset dependencies. Coordinates are pixels, never anti-aliased.
"""
from pathlib import Path
import argparse
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'game/art/pixel_quarry/characters'
P = dict(i='#101825', k='#1A2638', s='#2F4157', m='#53677B', h='#84939B',
         v='#47334E', w='#765066', b='#834740', o='#CB7045', a='#F3A451',
         g='#FFDC97', l='#FFF1CF', d='#214452', t='#28666E', j='#3D9994',
         e='#80D5BE', f='#C6F4DA', r='#B64250', c='#F26356', y='#FFA27D')
def xy(s):
    a = [int(v) for v in s.split()]
    return list(zip(a[::2], a[1::2]))
class Sprite:
    def __init__(self,n):
        self.im=Image.new('RGBA',(n,n)); self.d=ImageDraw.Draw(self.im)
    def p(self,c,s,b=None):
        self.d.polygon(xy(s),fill=P[c],outline=P[b] if b else None)
    def q(self,c,s,w=1):
        self.d.line(xy(s),fill=P[c],width=w)
    def dot(self,c,s):
        self.d.point(xy(s),fill=P[c])
    def rect(self,c,v):
        self.d.rectangle(v,fill=P[c])
    def ellipse(self,c,v,outline=None):
        self.d.ellipse(v,fill=P[c],outline=P[outline] if outline else None)
    def save(self,name):
        self.im.save(OUT/(name+'.png'),optimize=True)

def guardian(attack=False):
    z=Sprite(48); p=z.p;q=z.q;u=z.dot
    # The cloak cutout and negative space under armpit are part of the silhouette.
    p('v','15 17 29 16 34 21 33 30 36 36 30 36 28 38 24 35 15 35 12 38 8 36 12 28','i')
    p('r','14 21 21 19 20 29 13 34 10 34');p('b','26 19 30 22 32 34 27 32')
    p('k','17 31 23 30 24 35 20 42 11 42 11 40 15 37','i')
    p('s','16 33 22 32 19 37 15 38');q('h','16 34 20 33');q('t','12 40 16 39 19 39')
    p('s','25 31 32 31 32 37 34 40 34 43 24 43 23 41 26 38','i')
    p('m','26 33 31 32 30 37 26 37');q('h','26 33 30 33');q('j','25 40 30 39');q('t','26 41 32 41')
    # Right hand: tempered split-head hammer, forward + low in the swing frame.
    if attack:
        q('i','29 23 44 26',5);q('o','30 22 44 25',2)
        p('s','39 19 43 18 46 20 46 26 43 30 39 28 40 24','i')
        p('e','41 20 44 19 45 21 41 23');q('j','41 25 44 23');q('g','31 22 35 23')
    else:
        q('i','32 33 40 11',4);q('o','33 31 40 12',2)
        p('s','34 9 37 5 41 6 43 9 46 10 45 15 41 17 36 14','i')
        p('m','35 9 38 7 41 8 42 11 39 12');p('j','42 11 45 11 44 14 41 15')
        q('f','36 9 38 7 40 7');q('a','34 27 36 23')
    # Overlapping shoulder/cuirass plates. Upper left lit.
    p('t','15 18 22 15 29 17 33 20 31 27 27 32 18 30 15 26','i')
    p('m','19 18 24 17 28 19 24 23 20 22');p('j','24 23 29 19 30 22 26 26 22 26')
    q('e','20 20 23 21 26 20');q('k','20 26 25 28 29 25')
    p('s','28 17 32 17 35 20 35 24 31 26 28 23','i')
    p('m','29 18 32 18 34 20 31 21 28 20');q('h','30 18 32 18')
    p('b','30 25 34 23 37 24 37 28 33 30 31 29','i');q('a','33 26 36 25')
    p('b','19 28 29 27 28 31 20 32','i');z.rect('g',(23,29,25,30))
    # Helmet and rear swept copper plume, shaded visor.
    p('r','14 11 10 10 7 11 8 8 12 6 11 4 17 4 21 6 24 9 22 12','i')
    p('c','9 8 13 7 13 5 18 6 21 8 16 7 14 9')
    p('s','16 11 18 8 25 7 29 10 30 15 28 19 23 21 17 17','i')
    p('m','17 11 20 9 25 8 28 11 28 13 23 13 19 15')
    p('h','18 12 21 9 24 9 22 12 20 13');q('e','19 11 21 10')
    p('d','20 15 28 13 29 14 27 18 23 19 20 17')
    q('a','22 15 28 14');u('g','27 14 28 14');q('j','24 18 27 16')
    # Asymmetric heraldic shield: brass bevel, enamel field and inlaid pick.
    off=2 if attack else 0
    def sp(c,s,b=None):
        v=xy(s);z.d.polygon([(x+off,y) for x,y in v],fill=P[c],outline=P[b] if b else None)
    def sq(c,s):z.d.line([(x+off,y) for x,y in xy(s)],fill=P[c])
    sp('b','5 21 12 17 19 19 22 22 20 32 15 38 10 36 5 31 3 25','i')
    sp('a','5 22 12 18 18 20 20 22 18 29 13 35 9 32 5 28')
    sp('t','6 23 12 20 18 21 19 23 17 29 13 33 9 30 6 27')
    sp('j','6 23 12 20 16 21 12 24 9 28 7 27')
    sq('g','6 22 12 19 15 20');sq('r','17 32 14 36')
    sp('d','10 25 13 22 16 23 17 25 14 24 12 27 10 29 9 28')
    sq('f','9 25 12 23 15 23');sq('e','13 24 10 28')
    return z

def sentinel(attack=False):
    z=Sprite(48);p=z.p;q=z.q
    # Tripod surveyor, cable tether, forked survey mast.
    p('d','19 25 29 25 33 31 33 35 29 36 28 32 22 30 20 33 15 34 13 31','i')
    q('m','24 30 29 32 30 35')
    p('s','14 27 21 28 18 34 13 36 11 41 8 43 4 42 7 39 8 34','i')
    p('m','13 30 18 29 16 32 11 35 9 35');q('j','10 36 9 39');q('e','7 41 10 40')
    p('s','29 26 34 26 37 33 39 37 41 40 40 42 34 42 33 39 33 35 29 32','i')
    p('t','31 28 34 29 35 33 33 34 30 31');q('j','34 35 35 38 38 40')
    p('s','23 27 28 29 29 34 25 39 24 43 20 44 16 43 18 40 19 36 23 33','i')
    p('m','23 32 27 30 27 33 22 37 21 38 20 37');q('e','19 41 22 40')
    # Fork antenna behind body and hanging cable; isolated, readable apparatus.
    q('i','16 20 13 14 15 11 14 6',3);q('j','16 18 14 14 16 11 15 6')
    q('i','17 17 19 11 18 5',3);q('o','17 15 20 11 19 6')
    p('s','11 16 17 12 25 13 30 16 34 21 31 27 26 30 16 29 11 25 8 20','i')
    p('m','12 16 18 13 24 14 27 16 23 19 15 19');q('h','13 16 18 14 22 14')
    p('d','10 20 15 20 22 24 22 28 16 27 12 25')
    q('j','12 23 17 25 20 25');q('t','14 26 18 27')
    # Hooded optic faces camera; split warning stripe on copper ledge.
    p('b','19 19 26 16 30 16 34 19 34 23 29 27 22 26 19 23','i')
    p('a','20 19 26 17 30 17 32 19 26 20 22 22')
    p('k','22 22 28 19 32 20 31 23 26 25 23 24')
    q('c','24 22 28 21 30 21',2);q('g','26 22 28 21');z.dot('l','28 21')
    # Shoulder tool becomes a long extended drill in the warning pose.
    if attack:
        p('m','31 24 35 22 39 23 46 18 44 23 37 28 33 28','i')
        q('g','36 25 42 22 45 20')
    else:
        p('s','31 24 34 21 38 22 39 26 36 32 33 34 34 28 31 28','i')
        q('a','34 24 37 23 37 25');q('h','36 28 34 31')
    return z

def trapper(attack=False):
    z=Sprite(48);p=z.p;q=z.q
    # Loping silhouette / back leg trailing behind the weight-bearing heel.
    p('s','15 27 25 27 24 34 19 38 12 38 8 36 10 33 16 34 19 31','i')
    p('t','13 35 17 35 21 32 20 35 18 36 12 37');q('j','10 34 13 35')
    p('s','22 29 28 27 32 30 30 36 28 40 32 41 32 43 22 43 21 41 24 36','i')
    p('m','25 32 29 31 28 35 25 37 23 37');q('o','23 40 27 39');q('a','23 41 25 40')
    # Backpack spool with a cutaway ring and exposed induction lash.
    q('i','12 29 7 28 5 24 5 17 8 12 12 11',3);q('j','12 29 8 27 6 24 6 17 9 13 12 12')
    z.ellipse('k',(4,14,18,29),'i');z.ellipse('o',(5,14,18,27),'i');z.ellipse('a',(6,15,17,25))
    z.ellipse('d',(8,16,16,24));z.ellipse('j',(9,17,14,23));z.ellipse('i',(10,18,13,21))
    q('g','7 18 8 16 12 15');q('m','6 24 8 26 12 27')
    # Tail of deep turquoise scarf breaks into forked triangles on the left.
    p('t','21 17 25 17 24 28 21 32 14 32 9 35 9 31 5 32 8 28 16 24','i')
    p('j','18 23 23 20 22 25 17 29 12 29 9 31 10 28')
    p('e','16 26 20 23 18 26 14 28 12 28')
    p('b','21 20 27 17 31 18 33 24 28 31 21 32 18 28','i')
    p('o','22 20 27 18 29 19 27 23 24 24 21 23')
    q('a','22 21 26 19');p('s','20 27 25 25 29 25 27 30 22 31')
    q('a','21 28 27 26');z.rect('g',(23,27,24,28))
    # Pointed hood opening, goggles and two bright lenses.
    p('d','15 17 17 13 16 8 20 9 21 6 28 8 32 10 34 15 32 18 27 21 20 21','i')
    p('j','17 15 18 12 18 9 21 10 22 7 27 9 29 11 24 12 21 15')
    q('e','21 10 23 9 25 9');p('t','18 16 21 13 29 10 32 12 29 14 23 16 20 19')
    p('k','23 15 30 12 32 13 32 16 29 19 24 20 22 18')
    q('a','24 16 26 15',2);z.dot('l','25 15');q('a','29 14 31 14',2)
    q('b','25 18 28 18 30 17');q('j','21 19 24 20 27 19')
    # Whip-caster/tool barrel, horizontal silhouette has a square fork at muzzle.
    oy=-5 if attack else 0
    def wp(c,s,b=None):
        z.d.polygon([(x,y+oy) for x,y in xy(s)],fill=P[c],outline=P[b] if b else None)
    def wq(c,s,w=1):z.d.line([(x,y+oy) for x,y in xy(s)],fill=P[c],width=w)
    wp('s','28 24 33 21 33 20 38 20 40 18 44 18 42 21 45 22 44 24 38 26 34 26 31 30 28 29','i')
    wp('m','30 24 35 22 39 22 42 20 40 23 34 24 32 26')
    wq('e','35 21 38 21 41 19');wq('a','33 25 36 24');wq('j','39 25 43 23')
    p('b','27 24 31 22 32 25 29 29 25 28','i') if not attack else p('b','27 22 29 18 32 18 32 21 28 25 25 25','i')
    q('a','27 25 29 23') if not attack else q('a','27 22 29 20')
    return z

def elite(attack=False):
    z=Sprite(48);p=z.p;q=z.q
    # Bell-keeper: inverted bell, split cape and angular piston heels.
    p('v','17 19 29 17 36 23 36 31 39 36 33 34 32 37 28 33 22 34 17 32 10 37 12 27','i')
    p('r','16 23 21 24 20 30 14 33');p('w','30 22 34 23 35 31 30 29')
    p('s','17 29 22 30 20 35 16 37 14 42 8 43 7 41 11 38 12 34','i')
    p('m','15 32 20 31 18 34 14 36');q('a','10 40 14 38');q('o','9 41 13 41')
    p('s','27 29 32 29 34 35 30 39 31 43 23 43 22 41 26 38 27 35','i')
    p('m','29 32 32 32 32 35 29 37 27 37');q('a','25 40 28 38');q('o','25 42 29 41')
    # Scythe-y crown with open negative space (signal versus the small sentinel's stalks).
    p('b','19 19 11 16 7 11 7 5 10 9 10 7 13 13 19 14 21 16','i')
    q('o','9 8 9 11 13 15 16 16');q('a','11 10 13 13 16 14')
    p('b','27 16 32 11 35 11 37 7 38 2 40 6 39 13 35 17 31 18','i')
    q('a','32 14 36 12 38 8');q('o','33 16 37 14')
    # Suspended bell domed shell and the furnace/eye slung under its lip.
    p('s','14 20 15 16 20 12 26 11 31 14 33 18 36 20 36 23 31 25 23 27 14 25 11 22','i')
    p('m','16 17 20 14 25 12 28 13 24 17 18 20 15 19')
    p('w','24 17 28 14 30 15 31 19 26 21 21 21')
    p('b','13 21 23 22 34 19 35 21 26 24 17 24 13 23')
    q('g','14 21 18 22 21 22');q('a','27 22 33 20')
    p('k','18 25 24 25 31 23 31 27 27 31 21 31 18 28','i')
    q('r','21 26 25 27 29 25',2);q('c','22 26 25 27 28 25');z.dot('g','26 26 27 25')
    p('b','12 23 17 24 15 30 11 32 7 31 6 28 7 25','i');q('a','7 27 11 25 14 25')
    # Swinging excavation claw with a cutout rather than a solid triangle.
    if attack:
        p('b','31 24 33 21 37 18 40 13 40 8 44 12 46 17 45 23 42 27 39 28 42 23 42 20 39 22 35 26','i')
        q('a','41 11 44 15 45 18');q('c','43 23 41 26')
    else:
        p('b','30 26 33 22 37 21 40 23 42 29 46 33 45 38 42 40 42 36 37 32 39 37 36 36 33 32 33 28','i')
        q('a','33 25 36 23 39 24 40 27');q('c','42 31 44 34 44 36')
    return z

def heart_phase1(attack=False):
    z=Sprite(72);p=z.p;q=z.q
    # Crouched mobile crucible: counterweighted back, two enormous clenched fists.
    p('v','15 35 28 27 48 27 59 37 56 52 48 55 43 50 34 54 25 52 19 55','i')
    # Heavily shod stumpy feet anchor the hunched shell to the ground.
    p('s','23 45 34 45 35 50 31 55 29 62 30 65 26 67 14 66 13 63 17 58 18 52','i')
    p('m','20 52 27 48 32 49 30 54 25 57 18 56');p('t','18 59 25 56 28 58 25 62 17 63')
    q('j','16 64 22 62 27 63');q('h','20 52 26 49');q('k','20 58 26 56')
    p('s','40 46 50 43 56 48 54 54 50 58 53 62 52 66 46 68 36 67 35 65 39 60 39 53','i')
    p('m','41 50 48 47 53 49 51 53 45 57 39 55');p('t','42 57 48 55 48 60 43 63 39 63')
    q('j','38 65 44 62 50 63');q('h','42 50 48 48 50 48');q('d','46 65 51 64')
    # Crooked chimney pair: not ears; dark mouths, copper ferrules, vertical ribs.
    p('s','18 23 14 12 14 9 21 7 25 9 27 20 23 24','i')
    p('m','16 11 20 10 23 12 24 19 20 20');p('k','15 9 20 8 23 9 19 11')
    q('a','17 15 22 14');q('t','19 18 23 17')
    p('s','40 17 42 7 47 4 52 6 52 9 49 19 44 22','i')
    p('m','43 9 48 8 50 8 47 16 42 17');p('k','43 7 47 5 50 6 47 8')
    q('a','43 12 49 11');q('t','43 15 47 14')
    # Shell is a single clear mountain of shale, deliberately lighter up-left.
    p('s','13 25 19 19 25 17 31 11 36 10 42 14 46 16 53 16 59 21 61 28 57 39 51 46 40 51 28 49 20 44 14 38 11 31','i')
    p('m','14 27 20 21 26 19 31 13 37 12 41 15 33 19 29 23 24 26 19 28')
    p('h','21 21 26 19 31 14 35 13 32 16 28 20 24 22')
    p('t','30 23 35 18 42 15 46 18 53 18 56 21 49 22 43 24 40 27 34 27')
    q('j','35 20 40 17 43 17');q('m','46 21 51 19 53 19')
    p('k','17 30 24 27 30 25 36 29 34 37 27 43 21 41 16 36')
    p('t','17 31 24 28 29 27 27 32 22 35 18 35');q('m','19 29 25 27')
    # Portcullis over chest: staggered black bars and visible heartbeat incandescence.
    p('b','29 29 37 23 47 22 52 27 51 36 46 43 38 47 29 45 25 39 25 34','i')
    p('o','27 34 33 27 40 24 47 24 48 26 40 27 34 30 29 36')
    p('k','29 35 34 30 40 27 47 26 49 29 47 36 42 41 36 43 29 41 27 38')
    p('r','30 35 36 30 41 29 47 28 47 33 44 38 39 41 33 41 29 38')
    p('c','32 36 36 32 42 30 45 30 43 36 39 39 34 40 31 38')
    p('a','34 36 37 33 40 35 43 32 42 36 38 39 35 39')
    q('k','32 32 34 40',2);q('k','37 29 39 38',2);q('k','42 27 44 34',2)
    q('g','34 36 35 38');q('o','30 42 35 44 41 42')
    # Small watchful head emerging from shell shoulder, different value from core.
    p('s','48 26 54 23 59 24 61 27 59 32 53 34 49 32','i')
    p('m','49 26 54 24 58 25 57 27 52 28');q('g','53 29 58 27');q('b','52 31 56 30')
    # Left shoulder and disproportionately broad mine jackhammer gauntlet.
    p('s','6 32 12 26 20 25 26 29 26 35 21 40 12 42 6 38','i')
    p('m','7 32 13 27 19 26 23 28 19 31 13 34');q('h','9 31 14 28 18 27')
    q('j','8 35 12 37 19 35');q('d','13 39 20 36')
    p('k','8 39 16 37 21 38 22 43 18 47 9 47 5 44','i')
    q('o','8 42 14 40 18 40',2);q('a','8 41 12 40')
    p('s','4 45 11 42 18 43 23 47 22 54 18 58 11 59 4 56 2 52','i')
    p('m','4 46 11 44 15 44 19 46 15 48 8 49 4 48');q('h','6 46 11 45')
    p('t','4 50 9 51 13 50 19 47 20 51 14 55 8 56 4 54')
    q('d','7 51 8 55');q('d','12 51 13 54');q('j','5 51 7 52')
    # Distant arm swivels, opening a visible gap between it and the breastplate.
    sy=-6 if attack else 0
    def arm(c,s,b=None):z.d.polygon([(x,y+sy) for x,y in xy(s)],fill=P[c],outline=P[b] if b else None)
    def aq(c,s):z.d.line([(x,y+sy) for x,y in xy(s)],fill=P[c])
    arm('s','54 34 59 29 63 30 65 34 64 39 60 41 55 39','i')
    arm('m','56 34 60 31 63 32 62 35 58 36');aq('j','56 34 59 32')
    arm('b','59 40 63 37 66 38 67 42 63 47 59 46','i');aq('a','61 40 64 39')
    arm('s','59 45 64 42 68 43 70 48 68 53 64 56 58 54 56 50','i')
    arm('t','59 46 64 44 67 45 66 48 61 51 58 50');aq('j','60 46 64 45')
    if attack:
        q('g','31 36 32 38');q('g','40 32 41 34')
    return z

def heart_phase2(attack=False):
    z=Sprite(72);p=z.p;q=z.q
    # Exploded crucible. Two separated shoulder jaws open around a bright unsupported heart.
    # Bottom anchor: centrifugal pedestal and three unconnected molten droplets.
    p('s','21 62 26 59 31 60 36 59 43 58 49 60 51 63 47 66 39 68 29 67 23 65','i')
    p('m','23 62 28 60 33 62 38 60 42 59 46 60 42 62 32 65 26 64')
    q('c','30 62 32 64 38 62');q('a','36 63 39 62');q('t','40 66 47 63')
    p('r','28 52 32 50 33 56 31 59 29 57','i');q('a','30 53 31 55')
    p('r','38 48 42 45 43 52 40 58 38 56','i');q('c','40 50 41 48')
    # Bracket left: long basalt splinters reach outward, glowing seams face the core.
    p('s','2 20 9 22 14 27 15 21 20 25 24 32 22 38 19 38 17 42 10 37 6 33 10 34 7 29','i')
    p('m','4 22 9 24 15 30 17 28 20 29 20 33 16 33 12 31');q('h','5 23 8 24 12 28')
    p('v','9 32 13 33 17 36 21 34 19 39 16 40 12 37')
    q('c','19 28 22 33 20 36');q('a','21 32 21 34')
    p('s','5 42 11 43 15 45 21 42 22 46 18 51 12 53 9 51 11 50 8 48','i')
    p('t','8 44 14 46 18 45 17 48 12 50');q('j','9 45 13 47');q('c','18 47 20 44')
    p('s','17 53 23 48 27 47 26 52 22 57 18 58','i')
    p('m','19 54 24 50 23 53 19 56');q('o','23 54 25 51')
    # Opposing raised furnace jaw, longer and steeper than left.
    p('s','44 27 46 20 51 16 55 14 56 8 60 4 61 14 65 11 68 6 67 17 64 24 59 27 57 32 51 35 47 33','i')
    p('m','46 26 48 21 54 17 57 15 58 9 59 8 60 17 55 21 52 22 49 27')
    p('t','53 24 59 19 64 16 66 12 65 19 61 23 58 24 55 29')
    q('j','58 20 63 17');q('h','48 23 53 19')
    q('r','46 23 46 29 50 33',2);q('c','46 24 47 29 50 31');q('a','47 26 48 29')
    p('s','52 39 56 35 62 34 68 29 68 34 63 39 66 39 61 44 55 46 52 44','i')
    p('m','54 39 58 36 62 36 66 32 63 37 58 40 54 41');q('j','55 39 58 37')
    q('c','53 41 55 44 59 43')
    p('s','48 48 51 47 56 49 61 48 57 53 53 55 48 53','i')
    p('t','50 50 54 50 57 51 53 53');q('c','49 49 51 49')
    # Mantle of dark top shards: gap to surrounding rock is maintained even at attack.
    p('s','20 17 17 12 16 6 21 9 24 12 24 5 27 8 29 16 26 21 22 21','i')
    p('m','18 9 22 12 26 17 22 16');q('r','25 12 27 16 26 19')
    p('s','31 13 32 8 35 3 37 9 41 7 38 14 35 17 32 17','i')
    p('t','33 12 35 7 36 10 35 14');q('c','35 15 38 11')
    # Anatomical / faceted heart, not a redrawn industrial furnace.
    dy=-2 if attack else 0
    def core(c,s,b=None):z.d.polygon([(x,y+dy) for x,y in xy(s)],fill=P[c],outline=P[b] if b else None)
    def cq(c,s,w=1):z.d.line([(x,y+dy) for x,y in xy(s)],fill=P[c],width=w)
    core('r','23 30 24 25 28 21 32 21 34 24 37 20 40 19 44 21 46 26 44 30 48 33 47 39 42 44 38 45 34 50 31 48 29 43 25 41 22 36','i')
    core('c','24 29 27 24 30 23 34 27 37 23 40 21 43 23 44 27 41 31 45 34 45 38 40 42 36 43 33 47 31 42 26 39 24 35')
    core('o','24 30 28 27 31 28 34 32 32 37 34 42 31 41 26 37')
    core('a','25 31 28 27 31 27 34 30 37 27 41 26 42 29 39 33 42 34 41 37 37 39 34 43 32 38 28 36')
    core('g','26 31 29 29 31 29 32 32 35 32 38 29 40 29 38 33 36 35 36 38 33 39 32 35 29 34')
    cq('l','28 32 30 31 31 33 33 34');cq('g','36 24 39 22')
    cq('r','26 32 28 35 28 38');cq('r','41 38 38 38 35 41');cq('c','31 27 33 29')
    # Asymmetric heart suspension: two hot tethers and cinders, not semi-transparent glow.
    q('r','20 31 23 30');q('o','18 28 19 29')
    q('r','44 27 46 26');q('c','49 37 51 36')
    z.dot('a','20 23 13 39 44 47 29 18 47 18 52 31')
    if attack:
        q('g','14 19 16 21');q('c','50 13 49 16');q('a','47 49 45 51');q('c','23 55 22 57')
    return z

ACTORS=dict(guardian=guardian,trapper=trapper,sentinel=sentinel,elite=elite,heart_phase1=heart_phase1,heart_phase2=heart_phase2)

def render(proof=None):
    OUT.mkdir(parents=True,exist_ok=True)
    tiles={}
    for name,fn in ACTORS.items():
        for atk in (False,True):
            sprite=fn(atk)
            sprite.save(name+('_attack' if atk else ''))
            tiles[name,atk]=sprite.im
    if proof:
        # 2x, purely nearest; captions only on the proof, never on game assets.
        canvas=Image.new('RGB',(984,454),'#101825')
        d=ImageDraw.Draw(canvas)
        d.text((18,12),'THE QUARRY  /  COMBATANTS',fill=P['g'],font=ImageFont.load_default(size=19))
        d.text((18,39),'ORIGINAL RASTER     /     REST + ACTION     /     2x NEAREST',fill=P['e'],font=ImageFont.load_default(size=12))
        for i,name in enumerate(ACTORS):
            x=12+(i%3)*322; y=67+(i//3)*186
            d.rectangle((x,y,x+313,y+178),fill='#24343E')
            d.text((x+10,y+8),['GUARDIAN','TRAPPER','SENTINEL','BELL-KEEPER','QUARRY HEART  /  SHELL','QUARRY HEART  /  FRACTURE'][i],fill=P['g'],font=ImageFont.load_default(size=14))
            for a in (False,True):
                im=tiles[name,a].resize(tuple(v*2 for v in tiles[name,a].size),Image.Resampling.NEAREST)
                center=x+80+int(a)*153; baseline=y+169
                canvas.paste(im,(center-im.width//2,baseline-im.height),im)
        canvas.save(proof)

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--proof')
    render(parser.parse_args().proof)
