#!/usr/bin/env python3
"""Assemble 60 Hz arena pose samples from duel_quarry.gd into two short GIF proofs."""
import argparse
from pathlib import Path
import runpy
from PIL import Image

TOOL = Path(__file__).with_name("render-pixel-proof.py")
compose = runpy.run_path(str(TOOL))["composite"]

def motion_proof(directory: Path):
    sets = {
        "quarry-motion-dash.gif": ("pixel-duel-800x600-anim-01-motion-*.json",),
        "quarry-motion-duel.gif": ("pixel-duel-800x600-anim-02-duel-*.json", "pixel-duel-800x600-anim-03-fall-*.json"),
    }
    for name, globs in sets.items():
        frames = sorted({p for g in globs for p in directory.glob(g)})
        if not frames:
            raise SystemExit(f"No pose samples available for {name}")
        images = []
        for p in frames:
            still = p.with_suffix(".png")
            compose(p,still)
            with Image.open(still) as im:
                images.append(im.convert("RGB").quantize(colors=256,dither=Image.Dither.NONE))
        # A real 60 Hz sample every three ticks = 50 ms; longer end hold separates loops.
        times = [50]*(len(images)-1)+[400]
        images[0].save(directory/name,save_all=True,append_images=images[1:],duration=times,loop=0,disposal=1)
        print(name, len(images), "frames")

if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("directory",type=Path)
    motion_proof(cli.parse_args().directory)
