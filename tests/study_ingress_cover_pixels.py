#!/usr/bin/env python3
"""Compare accepted ingress draw commands. PNGs are not native screenshots."""
import argparse
import importlib.util
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFont
from study_ingress_materials_pixels import alpha_rim, need, read


def actor_alpha(shot, renderer):
    out = Image.new('L', shot['size'])
    ax, ay, _, _ = map(round, shot['arena'])
    for a in shot['actors']:
        x, y, w, h = a['rect']
        texture = renderer.bitmap(a['path'], round(x+w)-round(x),
                                  round(y+h)-round(y), renderer.rgba(a['color']))
        layer = Image.new('L', shot['size'])
        layer.paste(texture.getchannel('A'), (ax+round(x), ay+round(y)))
        out = ImageChops.lighter(out, layer)
    return out


def runs(root, output):
    spec = importlib.util.spec_from_file_location('quarry_reconstruction',
                                                Path(__file__).parent.parent/'tools/render-pixel-proof.py')
    render = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(render)
    report = {}
    total = 0
    for width in (800, 1024):
        base, cand = root/f'baseline{width}', root/f'new{width}'
        names = sorted(p.name for p in base.glob('*.json'))
        need(len(names) == 28 and names == sorted(p.name for p in cand.glob('*.json')), width)
        for name in names:
            a, b = read(base/name), read(cand/name)
            tick = b['scene_state']['tick']
            gallery = name.startswith('gallery')
            desired = gallery and 52 <= tick < 62
            mark = [b['ops'][i] for i in b['cover']]
            stripped = dict(b, ops=[op for i, op in enumerate(b['ops']) if i not in b['cover']], cover=[])
            need(a == stripped, ('accepted state/tape/material/sprites/rim changed', width, name))
            need(bool(mark) == desired, ('wrong cue gate', width, name))
            if tick == 52:
                events = {e['kind'] for e in b['last_events']}
                if gallery:
                    need('cover_stops_contact' in events and 'parry' not in events, (width,name,events))
                else:
                    need('parry' in events and 'cover_stops_contact' not in events, (width,name,events))
            total += 1
            if not mark:
                continue
            need(len(mark) == 5 and all(op['private_cover']=='contact' for op in mark), (width,name,len(mark)))
            counterpart = (name.removesuffix('-reduced.json')+'.json' if '-reduced' in name
                           else name.removesuffix('.json')+'-reduced.json')
            other = read(cand/counterpart)
            need(mark == [other['ops'][i] for i in other['cover']], ('Reduced differs', width,name))
            after_cover = range(b['cover'][-1]+1,len(b['ops']))
            need(all(any(b['ops'][i] == a for i in after_cover) for a in b['actors']+b['rims']),
                 ('foreground priority changed', width,name))
            p, q = (output/f'{width}-{name[:-5]}-{x}.png' for x in ('before','after'))
            render.composite(base/name,p)
            render.composite(cand/name,q)
            before, after = Image.open(p).convert('RGB'), Image.open(q).convert('RGB')
            diff = ImageChops.difference(before, after)
            zero = Image.new('RGB',diff.size)
            need(Image.composite(diff,zero,alpha_rim(b)).getbbox() is None, ('warning covered',width,name))
            need(Image.composite(diff,zero,actor_alpha(b,render)).getbbox() is None, ('actor covered',width,name))
            size = diff.getbbox()
            r, g, blue = diff.split()
            visible = diff.width * diff.height - ImageChops.lighter(ImageChops.lighter(r,g),blue).histogram()[0]
            need(size and visible >= 36, ('cue occluded',width,name,visible))
            report[f'{width}/{name}'] = {'visible':visible,'box':size,
                                         'opaque_rim':alpha_rim(b).histogram()[255]}
    # Small, lossless scrutiny pane from actual accepted t52 command captures.
    plate = Image.new('RGB',(800,492),'#132024')
    painter = ImageDraw.Draw(plate)
    font = ImageFont.truetype('DejaVuSans.ttf',14)
    painter.text((16,12),'Галерея: опора остановила удар · t52 · реконструкция команд Godot',font=font,fill='#dce7dc')
    for row,width in enumerate((800,1024)):
        x0,y0,_,_=report[f'{width}/gallery-t52.json']['box']
        yy=44+row*222
        for col,variant in enumerate(('before','after')):
            path=output/f'{width}-gallery-t52-{variant}.png'
            frame=Image.open(path).convert('RGB')
            crop=frame.crop((x0-85,y0-16,x0+103,y0+80)).resize((376,192),Image.Resampling.NEAREST)
            xx=16+col*392
            painter.text((xx,yy),f'{width} · '+('прежде' if col==0 else 'после'),font=font,fill='#9cafbb')
            plate.paste(crop,(xx,yy+22))
    plate.save(output/'cover-contact.png',optimize=True)
    return {'pairs':total,'changed_pairs':len(report),'rasters':report}


if __name__ == '__main__':
    args=argparse.ArgumentParser()
    args.add_argument('capture_parent',type=Path)
    args.add_argument('output',type=Path)
    a=args.parse_args()
    a.output.mkdir(mode=0o700,parents=True,exist_ok=False)
    report=runs(a.capture_parent,a.output)
    (a.output/'cover-proof.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report))
