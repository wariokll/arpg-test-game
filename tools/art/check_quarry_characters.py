"""Verify original PNG dimensions, identical reproduction, transparency, palette and framing."""
from PIL import Image,ImageColor,ImageChops
from quarry_characters import ACTORS, OUT, P

def check():
    colors={ImageColor.getrgb(v) for v in P.values()}
    cards=[]
    for name,fn in ACTORS.items():
        side=72 if name.startswith('heart') else 48
        frames=[]
        for atk in (False,True):
            path=OUT/(name+('_attack' if atk else '')+'.png')
            with Image.open(path) as im:
                assert im.format=='PNG' and im.mode=='RGBA' and im.size==(side,side),path
                alpha=im.getchannel('A'); box=alpha.getbbox()
                assert {v for n,v in alpha.getcolors()}=={0,255},path
                assert box[0]>=1 and box[1]>=1 and box[2]<side and box[3]<side,path
                assert side-6 <= box[3]-1 <= side-3,path
                assert set(rgb[:3] for n,rgb in im.getcolors() if rgb[3]) <= colors,path
                assert im.tobytes()==fn(atk).im.tobytes(),path
                frames.append(im.copy())
        assert frames[0].tobytes()!=frames[1].tobytes(),name
        assert frames[0].getchannel('A').tobytes()!=frames[1].getchannel('A').tobytes(),name
        cards.append((name,frames[0].getchannel('A').tobytes()))
    assert len({v for name,v in cards})==len(cards)
    print('12/12 native sprite frames: dimensions, binary alpha, safe margins, foot anchor, color membership, rerender bytes PASS; 6/6 unique silhouettes and pose changes PASS.')
if __name__=='__main__':check()
