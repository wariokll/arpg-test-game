"""Check game cels and their manifest, without running game logic."""
import json
from PIL import Image, ImageColor, ImageChops
from quarry_characters import ACTORS, OUT, P
from quarry_motion import HEROES, frame

def check():
    manifest=json.loads((OUT/'motion.json').read_text())
    colors={ImageColor.getrgb(v) for v in P.values()}
    assert list(manifest)==list(ACTORS)
    count=0
    for name,fn in ACTORS.items():
        manifest_actor=manifest[name]
        n=72 if name.startswith('heart') else 48
        assert manifest_actor['size']==[n,n] and manifest_actor['pivot']==[n//2,n-4]
        expected=['','attack','windup','recover','hit','death_a','death_b']
        expected+=['idle_b','walk_a','walk_b','walk_c']
        if name in HEROES:
            expected+=['dash']
        assert manifest_actor['poses']==expected
        assert all(pose in expected and ms>0 for sequence in manifest_actor['preview_ms'].values() for pose,ms in sequence)
        bbox={}
        masks={}
        rgba={}
        for pose in expected:
            path=OUT/(name+('_'+pose if pose else '')+'.png')
            source=fn(pose=='attack') if pose in ('','attack') else frame(name,pose)
            with Image.open(path) as im:
                assert im.format=='PNG' and im.mode=='RGBA' and im.size==(n,n),path
                assert set(rgb[:3] for _,rgb in im.getcolors() if rgb[3])<=colors,path
                alpha=im.getchannel('A')
                assert {v for _,v in alpha.getcolors()}=={0,255},path
                b=alpha.getbbox()
                assert b[0]>=1 and b[1]>=1 and b[2]<n and n-5<=b[3]<=n-2,(path,b)
                assert source.im.tobytes()==im.tobytes(),path
                bbox[pose]=b
                masks[pose]=alpha.copy()
                rgba[pose]=im.tobytes()
                if pose not in ('','attack'):
                    count+=1
        assert len(set(rgba.values()))==len(expected),name
        for pa,pb in (('windup','attack'),('attack','recover'),('hit',''),('death_a','death_b')):
            # A warning, impact, flinch or collapse is distinct even in silhouette only.
            difference=ImageChops.difference(masks[pa],masks[pb])
            assert difference.histogram()[255]>24,(name,pa,pb)
        assert bbox['death_b'][1]>bbox['death_a'][1]>bbox[''][1],name
        walks=['','walk_a','walk_b','walk_c']
        assert len({masks[p].tobytes() for p in walks})==len(walks),name
        assert abs(bbox['walk_a'][3]-bbox['walk_c'][3])<=1,name
        for i, pose in enumerate(walks):
            prev=walks[i-1]
            difference=ImageChops.difference(masks[pose],masks[prev])
            assert difference.histogram()[255]>24,(name,pose,prev)
        assert ImageChops.difference(masks['idle_b'],masks['']).getbbox(),name
    assert count==56
    print('56/56 additional cels: exact-canvas RGBA, binary alpha, palette, baseline, reproducible pixels; animation pairs and collapse shapes differ tested.')
if __name__=='__main__':
    check()
