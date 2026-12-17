#!/usr/bin/env python3
"""Pillow reconstruction of the staged scene's actual ordered Arena draw commands."""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont


def rounded(x):
    return math.floor(x + 0.5)


def line(draw, points, fill, width):
    draw.line([tuple(p) for p in points], fill=fill, width=max(1, rounded(width)))


def paint(source_dir, sample, show_thread):
    size = tuple(map(rounded, sample["size"]))
    image = Image.new("RGBA", size, "black")
    protected = Image.new("1", size)
    for op in sample["ops"]:
        kind = op["type"]
        fg = tuple(op["color"])
        if kind == "thread_cue" and not show_thread:
            continue
        if kind in ("sprite", "thread_cue"):
            source = Image.open(source_dir / op["tex"]).convert("RGBA")
            if op.get("omit"):
                removed = ImageDraw.Draw(source)
                for texel in op["omit"]:
                    removed.point(tuple(texel), fill=(0, 0, 0, 0))
            if fg != (255, 255, 255, 255):
                source = ImageChops.multiply(source, Image.new("RGBA", source.size, fg))
            x, y, width, height = map(rounded, op["rect"])
            if width > 0 and height > 0:
                image.alpha_composite(source.resize((width, height), Image.Resampling.NEAREST), (x, y))
        else:
            layer = Image.new("RGBA", size)
            draw = ImageDraw.Draw(layer)
            if kind == "fill":
                draw.polygon([tuple(p) for p in op["points"]], fill=fg)
            elif kind == "line":
                line(draw, op["points"], fg, op["width"])
                if op.get("protected"):
                    line(ImageDraw.Draw(protected), op["points"], 1, op["width"])
            else:
                raise ValueError(f"unexpected canvas command: {kind}")
            image.alpha_composite(layer)
    return image.convert("RGB"), protected


def render(input_file, destination):
    samples = json.loads(input_file.read_text())
    margin, title_h, gutter = 16, 54, 12
    width = max(rounded(s["size"][0]) for s in samples)
    height = sum(rounded(s["size"][1]) + title_h + gutter for s in samples)
    proof = Image.new("RGB", (width * 2 + margin * 3, height + margin * 2 + 32), "#142027")
    draw = ImageDraw.Draw(proof)
    blurb = ImageFont.load_default(size=21)
    title_font = ImageFont.load_default(size=18)
    name_font = ImageFont.load_default(size=15)
    draw.text((margin, margin), "RECONSTRUCTION OF ACTUAL STAGED ARENA DRAW COMMANDS  /  NOT A NATIVE SCREENSHOT",
              fill="#f3eee5", font=blurb)
    y = margin + 32
    visible = 0
    for sample in samples:
        off, _ = paint(input_file.parent, sample, False)
        on, protected = paint(input_file.parent, sample, True)
        diff = ImageChops.difference(off, on)
        under_stroke = diff.point(lambda p: int(p != 0) * 255).convert("L").point(lambda p: int(p != 0) * 255)
        altered = ImageChops.multiply(under_stroke, protected.convert("L")).getbbox()
        assert altered is None, (sample["title"], altered)
        has_change = diff.getbbox() is not None
        visible += int(has_change)
        caption = sample["title"] if has_change else sample["title"] + " (occluded by regular Arena layers)"
        draw.text((margin, y + 6), caption, fill="#83d8cf", font=title_font)
        draw.text((margin, y + 31), "NATIVE COMMANDS WITH CUE LAYER OMITTED", fill="#f3eee5", font=name_font)
        draw.text((width + 2 * margin, y + 31), "SAME COMMANDS WITH CUE LAYER ENABLED", fill="#f3eee5", font=name_font)
        proof.paste(off, (margin, y + title_h))
        proof.paste(on, (width + 2 * margin, y + title_h))
        print(f"{sample['title']}: zero changed raster pixels on native line reconstruction")
        y += off.height + title_h + gutter
    assert visible > 0, "no visible cue in any reconstructed sample"
    proof.save(destination)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("commands", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    render(args.commands, args.output)
