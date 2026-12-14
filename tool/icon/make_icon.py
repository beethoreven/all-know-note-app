"""Draws the 全知筆記 app icon: an owl that is a notebook, on the turquoise of clear shallow water.

    python make_icon.py <out dir>

Writes (1024×1024 PNG):
  icon_1024.png                 full icon (legacy launchers, website)
  adaptive_foreground_1024.png  artwork only, shrunk into the adaptive-icon safe zone
  adaptive_monochrome_1024.png  one-colour silhouette for Android 13 themed icons

Needs cairosvg (and the cairo library) and Pillow. The source of truth is this script, not the PNGs.
"""

from __future__ import annotations

import io
import sys
from pathlib import Path

import cairosvg
from PIL import Image, ImageChops

WATER_LIGHT = "#8BE6E0"
WATER = "#45CFCB"
WATER_DEEP = "#17A3A6"
PAPER = "#FDFFFE"
SPINE = "#0B757B"
LINE = "#BFE3E1"
EYE = "#0A4F54"
BEAK = "#F2B84B"

# Adaptive icons crop to about the middle 61%.
ADAPTIVE_SCALE = 0.72

# The body: a notebook whose two upper corners are drawn up into ears.
BODY = ("M232 196 C262 236 318 252 372 246 L652 246 C706 252 762 236 792 196 "
        "C812 250 812 300 812 340 L812 792 Q812 852 752 852 L272 852 Q212 852 212 792 L212 340 C212 300 212 250 232 196 Z")


def eyes(fill: str, ring: str, pupil: str) -> str:
    out = []
    for x in (398, 626):
        out.append(f'<circle cx="{x}" cy="446" r="122" fill="{ring}"/>')
        out.append(f'<circle cx="{x}" cy="446" r="92" fill="{fill}"/>')
        out.append(f'<circle cx="{x}" cy="446" r="54" fill="{pupil}"/>')
        out.append(f'<circle cx="{x + 20}" cy="424" r="17" fill="{fill}"/>')
    return "".join(out)


BEAK_SHAPE = "M512 520 L556 566 Q512 634 468 566 Z"


def lines(color: str) -> str:
    return "".join(f'<rect x="{x}" y="{y}" width="{w}" height="24" rx="12" fill="{color}"/>'
                   for x, y, w in ((320, 668, 384), (320, 724, 384), (320, 780, 240)))


def artwork() -> str:
    return (f'<path d="{BODY}" transform="translate(0,18)" fill="{WATER_DEEP}" opacity="0.45"/>'
            f'<path d="{BODY}" fill="{PAPER}"/>'
            + eyes(PAPER, WATER, EYE) + f'<path d="{BEAK_SHAPE}" fill="{BEAK}"/>' + lines(LINE)
            + f'<rect x="212" y="330" width="34" height="440" rx="17" fill="{SPINE}" opacity="0.18"/>')


def svg(body: str, background: bool) -> str:
    bg = (f'<defs><linearGradient id="w" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{WATER_LIGHT}"/>'
          f'<stop offset="1" stop-color="{WATER}"/></linearGradient></defs><rect width="1024" height="1024" fill="url(#w)"/>'
          if background else "")
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">{bg}{body}</svg>'


def scaled(body: str, factor: float) -> str:
    offset = 512 * (1 - factor)
    return f'<g transform="translate({offset:.1f},{offset:.1f}) scale({factor})">{body}</g>'


def render(text: str) -> Image.Image:
    return Image.open(io.BytesIO(cairosvg.svg2png(text.encode(), output_width=1024, output_height=1024))).convert("RGBA")


def main() -> None:
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    render(svg(scaled(artwork(), 0.92), True)).save(out / "icon_1024.png")
    render(svg(scaled(artwork(), ADAPTIVE_SCALE), False)).save(out / "adaptive_foreground_1024.png")

    def mask(body: str) -> Image.Image:
        return render(svg(scaled(body, ADAPTIVE_SCALE), False)).getchannel("A")

    ring = "".join(f'<circle cx="{x}" cy="446" r="108" fill="#000"/>' for x in (398, 626))
    pupil = "".join(f'<circle cx="{x}" cy="446" r="54" fill="#000"/>' for x in (398, 626))
    alpha = ImageChops.subtract(mask(f'<path d="{BODY}" fill="#000"/>'), mask(ring))
    alpha = ImageChops.subtract(alpha, mask(f'<path d="{BEAK_SHAPE}" fill="#000"/>' + lines("#000")))
    alpha = ImageChops.lighter(alpha, mask(pupil))
    mono = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
    mono.putalpha(alpha)
    mono.save(out / "adaptive_monochrome_1024.png")


if __name__ == "__main__":
    main()
