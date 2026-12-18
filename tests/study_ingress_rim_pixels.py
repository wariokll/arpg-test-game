#!/usr/bin/env python3
"""Compare actual accepted command stacks and reconstruct their opaque rim order."""
import argparse
import copy
import importlib.util
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw


def need(ok, what):
    if not ok:
        raise ValueError(what)


def load(p):
    return json.loads(p.read_bytes())


def marks(d):
    return {i + dt for i in d['cues'] for dt in (-1, 0)}


def line_mask(d, indexes):
    mask=Image.new('L',d['size'])
    x,y,w,h=map(round,d['arena'])
    for i in indexes:
        op=d['ops'][i]
        if op['color'][3]==1:
            # Match the reconstruction's actual local RGBA raster before moving to screen coordinates.
            layer=Image.new('RGBA',(w,h))
            pts=[tuple(map(round,p)) for p in op['points']]
            ImageDraw.Draw(layer).line(pts,(1,1,1,255),width=max(1,round(op['width'])),joint='curve')
            screen=Image.new('L',d['size']); screen.paste(layer.getchannel('A'),(x,y))
            mask=ImageChops.lighter(mask,screen)
    return mask


def masked_diff(left, right, mask):
    d=ImageChops.difference(left,right)
    return Image.composite(d,Image.new('RGB',d.size),mask)


def prove(before, after, out):
    spec = importlib.util.spec_from_file_location('quarry_reconstruction',Path(__file__).parent.parent/'tools/render-pixel-proof.py')
    render = importlib.util.module_from_spec(spec); spec.loader.exec_module(render)
    result=[]
    for flavor in ('dash-slide-t52','dash-slide-t52-reduced'):
        ap, bp = before/(flavor+'.json'), after/(flavor+'.json')
        a, b = load(ap), load(bp)
        am, bm=marks(a),marks(b)
        need(len(am)==len(bm)==4,flavor)
        strip=lambda d,ix:[op for i,op in enumerate(d['ops']) if i not in ix]
        need(strip(a,am)==strip(b,bm),(flavor,'non-marker order or content'))
        for f in ('size','arena','threat','snapshot'):
            need(a[f]==b[f],(flavor,f))
        need([a['ops'][i] for i in sorted(am)]==[b['ops'][i] for i in sorted(bm)],(flavor,'marker appearance'))
        need(min(am)>max(a['rims']) and max(bm)<min(b['rims']),(flavor,'actual stacking order'))
        mask=line_mask(b,b['rims'])
        overlaps=[ImageChops.multiply(mask,line_mask(b,[i])).histogram()[255] for i in b['cues']]
        need(all(c>0 for c in overlaps),(flavor,'no true pixel overlap',overlaps))
        clean=copy.deepcopy(b); clean['ops']=strip(b,bm)
        control=out/(flavor+'-no-cue.json'); control.write_text(json.dumps(clean),encoding='utf-8')
        names=[out/(flavor+'-'+k+'.png') for k in ('old','new','no-cue')]
        for p,q in zip((ap,bp,control),names):render.composite(p,q)
        prior,revised,no_cue=(Image.open(f).convert('RGB') for f in names)
        need(masked_diff(prior,no_cue,mask).getbbox() is not None,(flavor,'prior obscures no actual rim'))
        need(masked_diff(revised,no_cue,mask).getbbox() is None,(flavor,'new marker still obscures rim'))
        need(masked_diff(prior,revised,ImageChops.invert(mask)).getbbox() is None,(flavor,'unrelated pixels changed'))
        result.append({'frame':flavor,'opaque_per_stroke':overlaps})
    return result

if __name__=='__main__':
    p=argparse.ArgumentParser(); p.add_argument('before',type=Path);p.add_argument('after',type=Path);p.add_argument('out',type=Path)
    a=p.parse_args();a.out.mkdir(mode=0o700,parents=True,exist_ok=False)
    report=prove(a.before,a.after,a.out)
    (a.out/'rim-result.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report))
