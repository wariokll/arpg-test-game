#!/usr/bin/env python3
"""Compare two live headless render-command sets without editing game assets."""
import argparse
import importlib.util
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw


def need(ok, what):
    if not ok: raise ValueError(what)


def read(p): return json.loads(p.read_bytes())


def alpha_rim(d):
    mask=Image.new('L',d['size']);x,y,w,h=map(round,d['arena'])
    for op in d['rims']:
        if op['color'][3]!=1.0: continue
        layer=Image.new('RGBA',(w,h))
        ImageDraw.Draw(layer).line([tuple(map(round,pt)) for pt in op['points']],(1,1,1,255),width=max(1,round(op['width'])),joint='curve')
        pasted=Image.new('L',d['size']);pasted.paste(layer.getchannel('A'),(x,y));mask=ImageChops.lighter(mask,pasted)
    return mask


def run(root, out):
    spec=importlib.util.spec_from_file_location('quarry_reconstruction',Path(__file__).parent.parent/'tools/render-pixel-proof.py')
    render=importlib.util.module_from_spec(spec);spec.loader.exec_module(render)
    total=0; reviewed=0; contrasts={}
    for size in (800,1024):
        old=root/f'original{size}'; new=root/f'new{size}'
        names=sorted(p.name for p in old.glob('*.json'))
        need(len(names)==20 and names==sorted(p.name for p in new.glob('*.json')),size)
        for name in names:
            a,b=read(old/name),read(new/name)
            for k in ('size','arena','rims','actors','boundaries','scene_state','last_events','confirmed_tape_sha'):
                need(a[k]==b[k],(size,name,k))
            mode_pair=read(new/(name.removesuffix('.json')+'-reduced.json')) if '-reduced' not in name else b
            def materials(d):return [d['ops'][ix] for ix in d['materials']]
            need(bool(materials(b)) and materials(b)==materials(mode_pair),(name,'material and Reduced'))
            tags={op['private_material'] for op in materials(b)}
            needed={'gallery_stone','gallery_cap','gallery_foot'} if name.startswith('gallery') else {'sluice_floor','sluice_web','sluice_track','sluice_rivet'}
            need(needed.issubset(tags) and len(needed - tags)==0,(name,tags))
            need(a['hud'][1]==b['hud'][1],(name,'controls HUD unchanged'))
            expected_title='КАРЬЕР   /   '+('ГАЛЕРЕЯ' if name.startswith('gallery') else 'ЗАТВОР')
            need(b['hud'][0]['text']==expected_title and dict(a['hud'][0],text=expected_title)==b['hud'][0],(name,'only the room name changes'))
            total+=1
            if '-reduced' in name or '-t34.json' not in name and '-t52.json' not in name and '-t8.json' not in name:continue
            p,q=(out/f'{size}-{name[:-5]}-{s}.png' for s in ('old','new'))
            render.composite(old/name,p);render.composite(new/name,q)
            im_a,im_b=Image.open(p).convert('RGB'),Image.open(q).convert('RGB')
            diff=ImageChops.difference(im_a,im_b)
            need(diff.getbbox() is not None,(size,name,'render should differ'))
            mask=alpha_rim(b)
            if '-t8.json' in name:
                need(mask.histogram()[255]==0,(size,name,'approach has no actual threat earlier'))
            else:
                need(mask.histogram()[255]>0 and Image.composite(diff,Image.new('RGB',diff.size),mask).getbbox() is None,(size,name,'opaque threat pixels changed'))
            contrasts[f'{size}/{name}']={'opaque_rim_pixels':mask.histogram()[255],'difference_bounds':list(diff.getbbox())}
            reviewed+=1
    return {'matched_command_pairs':total,'normal_raster_pairs':reviewed,'samples':contrasts}

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('capture_parent',type=Path);parser.add_argument('output',type=Path);a=parser.parse_args()
    a.output.mkdir(mode=0o700,parents=True,exist_ok=False)
    r=run(a.capture_parent,a.output)
    (a.output/'materials-proof.json').write_text(json.dumps(r,indent=2)+'\n')
    print(json.dumps(r))
