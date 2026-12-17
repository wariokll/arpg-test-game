"""Hand-drawn motion cels composited onto the original Quarry pixel actors.

Rest and strike plates remain untouched. New limb, armor and shard contours are
drawn at native pixel resolution; no subpixel transforms or opacity effects.
"""

from pathlib import Path
import argparse
import json
from PIL import Image, ImageDraw, ImageFont
from quarry_characters import ACTORS, OUT, P, Sprite, xy
from quarry_enemy_motion import ENEMY_MOTION, CYCLE, enemy_move

HEROES = ('guardian','trapper')
TIMING = {
    'guardian': (180,90,125), 'trapper': (138,74,112), 'sentinel': (240,92,126),
    'elite': (266,100,152), 'heart_phase1': (292,120,166), 'heart_phase2': (256,118,170),
}
# Four drawable cels per cycle: planted A -> passed right -> planted B -> passed left.
LOOP = [('',112),('walk_a',96),('walk_b',112),('walk_c',96)]

def cut(z,points):
    z.d.polygon(xy(points),fill=(0,0,0,0))

def guardian_frame(pose):
    z=ACTORS['guardian']()
    p=z.p;q=z.q
    if pose == 'idle_b':
        # Shield rock and recut plume; same soles and body support.
        cut(z,'6 3 25 3 25 7 17 12 6 12')
        p('r','8 10 11 7 15 7 15 5 20 5 25 8 21 11 17 10 13 11 9 12','i')
        q('c','10 10 12 8 16 8 18 6 22 7')
        p('a','5 24 7 21 13 19 17 20 17 22 12 21 8 23 7 27')
        q('g','6 25 7 22 12 20 15 20');q('j','11 28 15 26')
    elif pose.startswith('walk_'):
        cut(z,'8 36 12 35 17 37 22 35 28 35 34 37 37 45 7 45')
        if pose == 'walk_a':
            p('k','16 34 22 34 24 37 20 40 14 40 10 38 11 35 16 37','i')
            q('m','16 36 20 35 21 37 18 38');q('j','11 37 15 38')
            p('s','26 32 31 32 32 36 32 39 35 42 35 43 23 43 24 40 26 37','i')
            p('m','27 34 30 34 31 37 28 38 26 37');q('e','24 42 29 40 32 41')
        elif pose == 'walk_b':
            p('s','25 33 32 33 34 35 34 38 31 39 31 41 26 41 24 38 27 36','i')
            q('m','27 35 30 34 33 36');q('j','27 39 29 38')
            p('s','17 32 23 33 22 37 18 40 17 43 6 43 6 41 12 40 13 36','i')
            p('m','16 35 21 34 20 36 16 38 13 39');q('e','8 42 12 42 15 40')
        else:
            p('k','15 34 20 34 21 37 18 41 12 43 8 42 9 40 13 38','i')
            q('j','10 41 13 40 16 40');q('m','15 36 18 35')
            p('s','26 33 31 33 33 36 29 37 28 39 30 40 30 43 22 43 21 41 23 37','i')
            q('m','26 35 30 34 31 35');q('e','23 41 27 41')
        q('t','15 35 12 33');q('a','13 34 14 32')
    elif pose in ('windup','recover','hit'):
        cut(z,'33 5 47 3 47 39 35 39 33 34 34 29 38 18 32 17')
        if pose == 'windup':
            # Continental overhead grip: upright elbow, left-set silver hammer.
            q('i','31 23 27 18 29 10',5);q('o','31 21 28 17 29 10',2)
            p('s','23 7 24 4 29 3 34 5 38 5 37 10 33 12 27 11','i')
            p('m','25 6 29 4 33 6 35 6 34 8 29 9 25 8')
            q('f','25 6 28 4 31 4');q('j','29 10 33 11 36 8')
            p('b','27 19 28 16 32 16 35 18 33 22 30 23','i');q('g','28 19 30 17 32 17')
        elif pose == 'recover':
            q('i','31 26 42 36',5);q('o','32 25 42 35',2)
            p('s','39 32 43 32 46 35 46 41 43 43 38 41 36 38','i')
            q('f','38 37 40 34 43 34');q('j','40 39 45 37',2)
            p('b','29 25 32 23 36 26 35 30 31 31','i');q('a','31 26 34 25')
        else:
            q('i','29 24 38 20 42 12',4);q('o','33 23 38 19 42 12',2)
            p('s','37 10 40 7 43 7 46 10 45 14 41 16 38 14','i')
            q('e','39 10 41 8 43 8')
            # Shield folds over the torso; exposed copper gouges along the rim.
            p('b','7 25 13 20 21 20 25 23 25 29 20 36 15 39 8 35 5 29','i')
            p('t','8 26 14 22 21 22 23 24 22 30 16 36 11 34 7 29')
            q('g','8 26 14 22 19 22');q('j','16 25 12 27 14 29 11 32');q('c','22 26 18 29 20 31')
    return z

def trapper_frame(pose):
    z=ACTORS['trapper']();p=z.p;q=z.q
    if pose == 'idle_b':
        cut(z,'4 29 11 30 15 33 13 39 5 38 3 35')
        p('t','5 33 10 31 13 31 15 33 13 35 10 35 8 38 8 35 4 36','i')
        q('e','6 34 10 33 13 33');q('a','7 19 9 17 11 16');q('j','9 22 11 23 14 21')
    elif pose.startswith('walk_'):
        cut(z,'7 34 15 33 20 33 23 35 30 34 35 37 35 45 6 45')
        if pose == 'walk_a':
            p('s','17 32 22 33 23 36 20 38 15 39 10 41 7 39 7 37 14 37','i')
            p('m','17 34 20 34 20 36 15 37 14 38');q('j','8 39 12 38')
            p('s','25 33 29 32 32 35 31 38 35 41 35 43 24 43 24 41 26 38','i')
            q('a','25 41 28 39 31 40');q('h','27 34 30 35')
        elif pose == 'walk_b':
            p('k','22 33 28 32 32 35 32 38 35 39 35 41 28 41 26 38 23 37','i')
            q('m','24 34 28 34 30 36');q('o','30 39 33 40')
            p('s','17 32 22 33 22 36 18 40 16 43 7 43 7 41 13 39 13 36','i')
            p('m','16 35 20 34 18 37 14 39 14 37');q('e','9 41 14 40')
        else:
            p('k','15 33 22 33 22 37 17 39 17 41 10 43 8 42 10 40 12 39 12 36','i')
            q('m','15 35 19 35 17 37');q('j','10 41 13 40')
            p('s','24 34 29 33 32 36 29 39 31 41 31 43 22 43 21 41 23 38','i')
            q('a','23 42 28 41');q('h','25 35 29 35')
        q('e','12 29 16 28 18 26')
    elif pose in ('windup','recover','hit'):
        cut(z,'33 16 47 15 47 34 34 36 33 30 31 28 32 25')
        if pose == 'windup':
            # Reload at the shoulder, with the muzzle drawing noticeably up-left.
            p('s','26 22 31 18 30 16 33 13 34 9 37 7 38 10 40 10 41 13 39 16 35 20 33 25 30 27','i')
            p('m','28 22 32 18 32 16 35 12 35 10 37 9 37 12 39 13 36 16 34 20 31 22')
            q('e','33 15 35 11 36 10');q('g','28 23 30 21')
            q('o','24 24 26 22 27 23')
        elif pose == 'recover':
            p('s','26 24 32 24 35 28 39 29 42 33 45 33 45 36 40 37 37 34 34 33 30 30 27 29','i')
            q('j','30 26 33 28 36 31 40 32');q('e','36 30 39 31 42 34')
            p('b','26 24 30 24 32 27 29 30 26 29','i');q('g','27 25 30 25')
        else:
            # Flinch: dropped caster and front-opened scarf.
            p('s','28 23 32 23 34 27 39 28 42 25 45 25 45 28 40 32 35 31 31 28 28 27','i')
            q('e','35 28 39 29 42 27');q('a','29 25 31 25')
            p('t','18 18 22 18 25 21 23 24 18 25 17 28 14 29 16 24 16 22','i')
            q('f','19 20 22 20 23 22 20 23 18 25')
    return z

def sentinel_frame(pose):
    z=ACTORS['sentinel']();p=z.p;q=z.q
    # Distinct tools and poses indicate charge, discharge, reset, damage.
    cut(z,'31 21 47 15 47 43 39 44 35 41 33 34 31 32')
    if pose == 'windup':
        p('s','32 25 35 20 38 19 38 15 40 11 43 12 42 17 43 20 41 24 37 28 39 36 37 42 34 42 34 38 32 32','i')
        q('h','36 22 39 20 40 15 41 13');q('c','39 18 41 15');q('j','35 32 37 35 36 39')
        q('a','26 21 29 20 30 21');q('c','23 23 25 24')
    elif pose == 'recover':
        p('s','30 26 34 24 37 26 41 28 42 31 45 30 45 33 42 35 39 34 36 30 34 33 35 38 38 41 35 43 32 41 31 36','i')
        q('j','33 30 36 28 40 30');q('a','40 32 43 33');q('m','33 34 33 38 36 41')
    else:
        p('s','31 24 34 21 38 22 38 26 35 31 39 35 39 40 41 41 40 42 35 43 34 41 34 38 31 36 30 31','i')
        q('j','35 31 36 34 35 37');q('o','32 25 34 23 36 23')
        cut(z,'13 4 20 4 20 10 19 12 13 11')
        q('m','14 13 14 10 11 9',2);q('c','29 19 27 22 30 24')
    return z

def elite_frame(pose):
    z=ACTORS['elite']();p=z.p;q=z.q
    cut(z,'36 16 47 15 47 42 40 43 34 37 34 33 36 28')
    if pose == 'windup':
        p('b','32 25 34 21 37 18 37 13 39 9 42 6 45 5 45 8 42 12 43 15 46 13 46 17 43 22 39 22 36 27','i')
        q('a','38 16 40 12 41 9 43 7');q('c','43 20 45 17');q('g','41 9 43 7')
    elif pose == 'recover':
        p('b','32 25 37 23 39 26 38 31 40 35 44 35 45 39 43 42 40 42 41 39 36 39 34 35 34 30','i')
        q('o','35 26 37 25 38 27 36 33');q('a','37 36 39 37 42 37 44 38')
    else:
        p('b','31 25 34 23 37 23 38 25 37 27 40 27 43 30 45 31 43 34 39 32 38 35 36 34 36 30 32 29','i')
        q('o','34 25 37 24');q('c','40 29 43 32')
        p('k','24 23 29 22 30 24 28 27 25 27');q('c','26 24 27 24')
    return z

def heart_frame(pose,phase):
    name='heart_phase'+str(phase)
    z=ACTORS[name]();p=z.p;q=z.q
    if phase == 1:
        cut(z,'2 38 5 38 9 40 20 39 24 46 24 57 16 61 1 60')
        if pose == 'windup':
            p('s','4 36 5 31 9 27 12 24 13 18 10 14 4 14 1 17 1 24 4 28 4 33','i')
            p('m','2 18 5 15 10 15 11 17 8 21 3 22');q('h','3 18 5 16 8 16')
            q('a','5 28 8 28 11 25',2);q('j','2 22 5 24 10 22')
            p('m','6 35 9 31 13 29 17 29 17 35 12 39 7 39','i');q('t','7 36 10 37 14 35')
            q('a','31 33 35 31');q('a','42 32 46 29')
        elif pose == 'recover':
            p('s','6 37 11 38 13 44 12 48 16 51 22 51 24 56 22 62 15 66 7 64 3 59 4 52 8 48 5 42','i')
            p('m','5 54 8 51 12 52 17 53 22 53 23 56 17 58 10 57 7 59 4 57')
            q('e','7 54 9 53 14 54');q('j','9 61 13 59 18 61')
            q('o','6 41 9 41 10 44')
        else:
            p('s','5 38 10 39 16 38 20 41 21 48 17 53 12 54 11 58 5 57 2 52 2 47 5 44','i')
            p('m','4 47 8 44 11 45 15 42 19 42 20 45 17 47 11 49 7 51 4 51')
            q('j','4 54 7 55 10 53')
            q('r','29 22 32 25 29 29 33 31 32 36',2);q('c','29 24 31 26 30 29 33 31')
    else:
        # The fractured phase expands and re-folds the stone cage. The core is kept legible.
        cut(z,'1 4 27 4 28 17 26 24 21 27 22 32 20 38 22 43 25 46 25 52 22 58 5 58 1 51')
        cut(z,'44 2 71 2 71 63 49 60 47 54 48 48 47 43 50 38 47 33 46 29')
        if pose == 'windup':
            p('s','10 29 11 20 15 15 19 14 17 22 18 26 23 29 22 35 17 39 13 38','i')
            q('m','12 31 12 24 16 18 18 17');q('c','19 27 21 30 20 34')
            p('s','45 22 48 15 53 11 56 10 54 18 52 22 49 28 52 32 51 37 46 39 45 35 47 30 44 27','i')
            q('m','49 17 52 13 54 12');q('a','46 24 48 26 48 30')
            p('s','20 50 18 46 19 42 23 39 25 42 23 46 25 49 23 54','i');q('o','20 44 23 42 23 44')
            p('s','46 45 49 41 54 39 56 40 53 45 49 47 49 50 46 50','i');q('c','48 44 51 42 52 42')
        elif pose == 'recover':
            p('s','1 24 10 24 12 30 17 32 20 36 18 43 15 45 12 42 11 36 6 32','i')
            q('m','3 26 8 26 11 31 15 34');q('o','17 37 16 41')
            p('s','5 48 8 46 16 48 20 46 23 47 20 56 16 58 12 57 10 55','i')
            q('j','8 49 13 51 16 51');q('c','18 52 20 49')
            p('s','47 32 51 27 57 28 61 23 67 22 66 27 61 32 59 42 53 45 48 41','i')
            q('m','49 34 53 29 57 30 63 26');q('c','50 35 53 37 51 40')
            p('s','53 47 60 43 65 42 63 47 56 53 53 58 49 57 49 54','i')
            q('j','52 53 56 49 62 45')
        else:
            p('s','2 23 9 20 12 23 15 28 19 31 18 37 15 40 14 35 9 32 10 30 7 26','i')
            q('m','5 23 9 22 11 24 13 28');q('c','16 31 17 34')
            p('s','3 44 7 42 11 46 15 47 17 45 20 46 20 52 15 56 11 52 8 51','i')
            q('j','6 44 11 49 15 50')
            p('s','49 19 55 13 57 8 61 8 60 16 58 23 56 25 55 31 51 38 47 38 47 33 50 28 49 25','i')
            q('m','51 20 57 14 58 10');q('c','50 30 51 33 48 35')
            p('s','54 42 56 38 61 37 66 32 67 35 64 40 61 44 58 46 58 49 55 52 52 51','i')
            q('j','56 43 58 40 63 38');q('a','55 45 54 49')
            q('r','36 25 35 30 38 33 34 37 35 43',2)
    return z

# Final death frames have permanently lowered silhouettes; no stretched actor
# sprites and no faded copy. Each actor leaves a distinctive object in the rubble.
DEATH = {
 'guardian': (
    [('v','9 33 17 28 26 31 34 36 39 40 37 42 21 43 9 41'),
     ('s','18 33 19 27 24 24 29 25 32 29 29 34 25 36 21 36'),
     ('b','4 30 12 27 19 29 23 34 22 39 16 43 9 42 5 38'),
     ('t','6 32 13 29 19 31 21 34 20 38 16 41 10 39 7 37'),
     ('s','24 36 27 33 34 35 37 39 35 42 24 43 22 40')],
    ['7 32 13 29 17 31','20 29 25 26 29 27','26 37 31 36'],
    [('v','7 40 12 36 25 37 31 39 39 39 44 42 39 43 11 43'),
     ('s','19 38 23 34 29 32 34 33 37 37 35 41 30 43 22 42'),
     ('b','3 35 9 32 15 32 21 35 22 39 20 42 14 43 7 41'),
     ('t','5 35 10 33 15 34 20 36 20 39 17 41 11 41 6 39')],
    ['6 35 10 33 14 34','23 36 29 34 33 35','28 38 32 36']),
 'trapper': (
    [('t','6 33 13 31 22 32 30 36 37 36 41 41 37 43 15 43 5 40'),
     ('b','13 32 20 29 26 31 29 34 24 38 20 38 16 42 9 41 11 37'),
     ('d','24 30 24 26 28 23 32 23 36 27 37 31 33 36 28 35'),
     ('o','4 31 10 29 15 32 15 36 11 40 5 38 3 34'),('d','6 32 11 31 13 33 11 37 6 36')],
    ['27 27 30 25 32 25','29 30 32 29 34 28','5 34 8 31 11 31'],
    [('t','5 37 12 39 17 36 24 36 31 38 41 39 44 42 36 43 11 43 4 41'),
     ('d','22 38 25 33 30 32 35 34 38 37 35 41 29 43 23 41'),
     ('o','4 36 8 33 13 34 17 36 17 39 13 43 7 42 4 40'),
     ('k','7 36 11 35 14 36 15 38 12 40 8 39')],
    ['7 36 10 35 13 35','25 36 29 34 32 34','29 38 32 37 34 38']),
 'sentinel': (
    [('s','6 39 13 33 20 36 32 36 40 41 39 43 26 43 21 40 13 43 5 42'),
     ('m','10 32 15 27 25 26 32 30 35 35 30 40 19 41 11 38'),
     ('b','22 34 29 29 34 31 35 35 31 39 25 38'),
     ('k','25 35 29 32 33 33 31 36 27 38')],
    ['11 34 17 28 22 28','10 41 14 38','28 34 31 33'],
    [('s','5 39 11 36 19 39 30 38 37 39 42 42 37 43 8 43'),
     ('m','11 37 16 32 24 31 32 34 36 39 31 43 22 43 14 41'),
     ('b','25 37 30 33 35 36 34 39 29 41'),
     ('k','27 37 31 35 33 37 31 39')],
    ['13 36 17 33 22 32','6 40 10 40','30 37 31 36']),
 'elite': (
    [('v','4 40 13 34 23 35 34 37 43 42 39 43 9 43'),
     ('s','10 35 14 29 20 24 26 24 33 29 36 35 31 41 21 42 13 39'),
     ('b','11 34 18 36 27 34 34 31 35 33 30 37 21 39 13 38'),
     ('b','29 30 33 23 37 20 39 15 40 21 37 27 34 31')],
    ['16 31 21 26 24 26','28 36 32 34','36 26 39 19'],
    [('v','5 40 12 37 17 38 24 36 33 39 40 39 44 42 40 43 7 43'),
     ('s','15 37 19 32 27 30 33 32 36 36 38 40 32 43 25 43 19 41'),
     ('b','17 37 24 38 34 35 36 36 33 39 24 41 18 40'),
     ('b','4 36 9 37 14 36 15 38 12 40 7 39 3 38')],
    ['19 35 26 32 30 33','21 38 25 38 30 37','5 37 9 38']),
 'heart_phase1': (
    [('v','7 61 16 55 25 54 34 56 48 55 55 57 65 62 65 66 57 68 16 68'),
     ('s','8 55 13 47 22 44 29 45 33 53 30 61 20 65 10 62'),
     ('s','23 47 31 41 39 38 49 42 58 42 63 47 62 56 53 63 39 64 27 59'),
     ('b','31 48 42 44 51 46 54 50 50 57 43 61 33 58 29 54'),
     ('k','34 50 42 48 49 49 50 52 45 57 41 59 35 57 31 53')],
    ['11 53 15 49 21 48','33 45 40 41 46 43','37 53 40 52 42 55 45 53'],
    [('v','6 62 14 58 25 61 36 58 49 60 61 60 66 65 63 67 15 68'),
     ('s','12 58 20 52 28 54 32 58 26 63 19 65 12 63'),
     ('s','29 55 33 51 45 48 52 51 58 55 60 60 53 63 42 66 33 63'),
     ('b','34 57 42 52 50 52 53 55 48 60 43 62 36 61'),
     ('k','37 57 44 54 49 55 46 58 41 60 36 59')],
    ['16 59 21 55 26 56','34 55 43 50 47 51','42 58 44 57']),
 'heart_phase2': (
    [('s','5 52 11 49 17 50 23 56 21 61 15 63 10 58'),
     ('s','49 50 56 43 63 41 66 42 65 47 58 54 55 57 50 57'),
     ('s','21 61 27 58 39 58 45 56 52 60 53 65 46 68 29 68 24 65'),
     ('r','27 44 30 38 36 39 39 41 43 38 48 40 48 46 44 53 38 57 34 55 31 51'),
     ('a','29 44 31 41 35 42 38 45 42 41 45 42 46 45 40 50 38 54 34 52 32 48')],
    ['10 52 16 53 20 56','51 51 58 46 63 44','31 44 34 44 36 47 40 47 42 44'],
    [('s','8 61 11 57 17 56 22 59 21 64 17 66 11 64'),
     ('s','24 62 29 59 38 61 47 58 55 60 63 58 66 63 59 66 44 68 30 67'),
     ('r','29 59 32 54 36 53 39 56 44 54 48 57 46 62 40 65 33 63'),
     ('o','32 59 34 56 37 57 39 59 43 56 45 58 43 61 39 63 34 62')],
    ['11 60 14 58 17 58','49 61 55 62 61 61','34 59 36 58 38 60'])
}

def death_frame(name,pose):
    boss=name.startswith('heart')
    z=Sprite(72 if boss else 48)
    a=0 if pose=='death_a' else 2
    shapes, glints=DEATH[name][a:a+2]
    for c,coords in shapes:
        z.p(c,coords,'i')
    z.q('j',glints[0]);z.q('m',glints[1]);z.q('g' if a==0 else 'o',glints[2])
    return z

def dash_frame(name):
    z=(guardian_frame if name=='guardian' else trapper_frame)('walk_b')
    p=z.p;q=z.q
    if name=='guardian':
        # Grounded shield charge, body disappears behind leading armour.
        p('b','15 21 24 18 31 19 34 24 32 33 27 39 20 37 16 32 14 26','i')
        p('t','16 23 24 20 30 21 32 24 30 32 27 36 21 35 18 31')
        q('g','16 24 24 20 28 20');q('f','24 26 27 24 30 24');q('j','26 27 23 30 25 32')
        q('c','10 25 6 27 4 27')
    else:
        # Coiled shoulder, stretched scarf and palm forward instead of gun barrel.
        cut(z,'33 16 47 15 47 33 34 34 32 30 33 25')
        p('b','29 25 34 22 39 21 41 18 44 18 46 21 45 25 40 27 33 29 29 30','i')
        p('o','31 25 35 23 40 23 42 20 44 20 44 23 40 25 35 27');q('g','42 20 44 20')
        p('t','21 23 19 28 14 30 11 29 6 32 1 31 4 29 2 28 7 28 12 25 15 26','i')
        q('e','5 29 8 29 12 27 15 28 18 26')
    return z

def frame(name,pose):
    if pose.startswith('death'):
        return death_frame(name,pose)
    if pose=='dash':
        return dash_frame(name)
    if name in ENEMY_MOTION and pose in ('idle_b', *CYCLE[1:]):
        return enemy_move(name,pose)
    if name.startswith('heart'):
        return heart_frame(pose,int(name[-1]))
    return globals()[name+'_frame'](pose)

def excerpt(name, mode):
    w,a,r=TIMING[name]
    return dict(idle=[('',520),('idle_b',210),('',400)],
        walk=LOOP if name in HEROES else list(zip(CYCLE, ENEMY_MOTION[name])), attack=[('windup',w),('attack',a),('recover',r)],
        hit=[('hit',100)], death=[('death_a',174),('death_b',300)])[mode]

def render(preview=None):
    result={}
    for name in ACTORS:
        poses=['windup','recover','hit','death_a','death_b']
        poses += ['idle_b','walk_a','walk_b','walk_c']
        if name in HEROES:
            poses+=['dash']
        for pose in poses:
            z=frame(name,pose)
            z.save(name+'_'+pose)
        n=48 if not name.startswith('heart') else 72
        result[name]={'size':[n,n],'pivot':[n//2,n-4],
                      'poses':['','attack',*poses],
                      'preview_ms':{k:excerpt(name,k) for k in (
                         ('idle','walk','attack','hit','death'))}}
    (OUT/'motion.json').write_text(json.dumps(result,indent=2)+'\n')
    if preview:
        anim_preview(preview)

def anim_preview(path):
    # Ordered preview loops with genuine unequal durations in browser-compatible GIF.
    cuts=[('idle',1050),('walk',850),('attack',640),('hit',290),('death',650),('rest',400)]
    pieces=[]
    foe_names=list(ACTORS)
    font=ImageFont.load_default(size=12)
    def select(sequence,t,loop):
        total=sum(ms for _,ms in sequence)
        t=t%total if loop else min(t,total-1)
        for pose,ms in sequence:
            if t<ms:
                return pose
            t-=ms
    def card(k,t):
        im=Image.new('RGB',(984,456),'#101825')
        d=ImageDraw.Draw(im)
        d.text((18,12),'THE QUARRY  /  ORIGINAL COMBAT ANIMATION',fill=P['g'],font=ImageFont.load_default(size=18))
        d.text((18,38),'2× NEAREST     /     '+{'rest':'PAUSE','walk':'LOCOMOTION','idle':'IDLE','attack':'ANTICIPATION → ACTIVE → RECOVER','hit':'FLINCH','death':'COLLAPSE → HOLD'}[k],fill=P['e'],font=font)
        for i,name in enumerate(foe_names):
            x=12+(i%3)*322; y=67+(i//3)*186
            d.rectangle((x,y,x+312,y+177),fill='#24343E')
            d.text((x+10,y+8),['GUARDIAN','TRAPPER','SENTINEL','BELL-KEEPER','QUARRY HEART  /  SHELL','QUARRY HEART  /  FRACTURE'][i],fill=P['g'],font=font)
            d.ellipse((x+100,y+157,x+213,y+168),fill='#192932')
            if k=='rest':
                pose=''
            elif k=='hit' and t>=100:
                pose=''
            elif k=='attack' and t>=sum(TIMING[name]):
                pose=''
            else:
                pose=select(excerpt(name,k),t,k in ('idle','walk'))
            prefix=name+'_'+pose if pose else name
            with Image.open(OUT/(prefix+'.png')) as src:
                s=src.resize(tuple(v*2 for v in src.size),Image.Resampling.NEAREST)
                im.paste(s,(x+156-s.width//2,y+166-s.height+8),s)
        return im
    for k,ms in cuts:
        pieces.extend(card(k,t) for t in range(0,ms,40))
    pieces[0].save(path,save_all=True,append_images=pieces[1:],duration=40,loop=0,disposal=2,optimize=True)

if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--preview',type=Path)
    render(ap.parse_args().preview)
