#!/usr/bin/env python3
"""Generate the text-free UI texture kit for Pocket Hold'em.

Run from anywhere with::

    python3 tools/gen_ui_assets.py

The script intentionally uses only Pillow drawing primitives.  Every source
shape is rendered at ``SUPERSAMPLE`` times its final size, then downsampled
with Lanczos.  PNGs are straight-alpha RGBA and carry an embedded sRGB ICC
profile.

Godot nine-patch margins (final pixels):

* ``frame_gold_128_m40.png`` and ``panel_*_128_m40.png``: 40 on all sides.
* ``button_*_320x112_m40.png``: left/right 40, top/bottom 40.
* ``icon_button_*_112.png`` is square and should not be stretched.

No font is loaded and no text-rendering API is used in this file.  All icons
are paths made from lines, polygons, ellipses and rounded rectangles.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
import math
import struct
import sys
import zlib

from PIL import Image, ImageChops, ImageCms, ImageDraw, ImageFilter


# ---------------------------------------------------------------------------
# Tunable constants
# ---------------------------------------------------------------------------

ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = ROOT / "assets" / "generated" / "ui"

SUPERSAMPLE = 4
PANEL_SIZE = 128
PANEL_PATCH_MARGIN = 40
PANEL_RADIUS = 28
BUTTON_SIZE = (320, 112)
BUTTON_PATCH_MARGIN = (40, 40, 40, 40)  # left, top, right, bottom
BUTTON_RADIUS = 24
ICON_SIZE = 96
ICON_BUTTON_SIZE = 112
SLIDER_GRABBER_SIZE = 64
ICON_LINE_WIDTH = 5

SHADOW_BLUR = 7
SHADOW_ALPHA = 105
INNER_GLOW_ALPHA = 34
GOLD_LINE_WIDTH = 2

# Required art-direction palette.
PAGE_BG = "#0d1414"
PANEL_BG = "#101a17"
EMERALD = "#174c38"
DEEP_EMERALD = "#0d2c21"
GOLD = "#b7924a"
BRIGHT_GOLD = "#e3c481"
DARK_GOLD = "#6f5a30"
IVORY = "#f3ece0"
ACTIVE_TEAL = "#3fd7a6"
DANGER_CORAL = "#e2624c"

# Small extensions are derived from the required palette by blending, rather
# than introducing unrelated hues.
BLACK = "#000000"
TRANSPARENT = (0, 0, 0, 0)


@dataclass(frozen=True)
class ButtonStyle:
    top: str
    bottom: str
    border: str
    inner: str


BUTTON_STYLES = {
    "gold": ButtonStyle(BRIGHT_GOLD, DARK_GOLD, BRIGHT_GOLD, GOLD),
    "green": ButtonStyle(EMERALD, DEEP_EMERALD, GOLD, BRIGHT_GOLD),
    "ghost": ButtonStyle(PANEL_BG, PAGE_BG, DARK_GOLD, GOLD),
    "teal": ButtonStyle("#1a5947", DEEP_EMERALD, ACTIVE_TEAL, "#9af0d4"),
    "danger": ButtonStyle("#54241e", "#211311", DANGER_CORAL, "#f09b8c"),
}

BUTTON_STATES = ("normal", "hover", "pressed", "disabled")

# The default gold set covers common navigation and poker actions.  Selective
# active/danger variants keep the output useful without tripling every icon.
ICON_NAMES = (
    "back", "close", "menu", "home", "tables", "shop", "profile",
    "trophy", "history", "settings", "cards", "chip", "lock", "check",
    "plus", "minus", "sound_on", "sound_off", "music", "gift", "info",
    "warning", "refresh", "play", "pause", "heart", "diamond", "club",
    "spade",
)
ACTIVE_ICON_NAMES = ("home", "tables", "shop", "profile", "check", "play")
DANGER_ICON_NAMES = ("close", "warning", "minus")


# ---------------------------------------------------------------------------
# Color and image helpers
# ---------------------------------------------------------------------------

def rgba(value: str | tuple[int, ...], alpha: int | None = None) -> tuple[int, int, int, int]:
    """Return an RGBA tuple from #RRGGBB, RGB, or RGBA."""
    if isinstance(value, str):
        value = value.lstrip("#")
        if len(value) != 6:
            raise ValueError(f"Expected #RRGGBB, got {value!r}")
        result = tuple(int(value[i:i + 2], 16) for i in (0, 2, 4)) + (255,)
    elif len(value) == 3:
        result = tuple(value) + (255,)
    else:
        result = tuple(value)
    if alpha is not None:
        result = result[:3] + (alpha,)
    return result  # type: ignore[return-value]


def blend(a: str | tuple[int, ...], b: str | tuple[int, ...], amount: float,
          alpha: int | None = None) -> tuple[int, int, int, int]:
    ca, cb = rgba(a), rgba(b)
    out = tuple(round(ca[i] * (1.0 - amount) + cb[i] * amount) for i in range(4))
    if alpha is not None:
        out = out[:3] + (alpha,)
    return out  # type: ignore[return-value]


def sc(value: float) -> int:
    return round(value * SUPERSAMPLE)


def box(rect: tuple[float, float, float, float]) -> tuple[int, int, int, int]:
    return tuple(sc(v) for v in rect)  # type: ignore[return-value]


def points(items: list[tuple[float, float]]) -> list[tuple[int, int]]:
    return [(sc(x), sc(y)) for x, y in items]


def canvas(size: tuple[int, int]) -> Image.Image:
    return Image.new("RGBA", (size[0] * SUPERSAMPLE, size[1] * SUPERSAMPLE), TRANSPARENT)


def rounded_mask(size: tuple[int, int], rect: tuple[float, float, float, float],
                 radius: float) -> Image.Image:
    mask = Image.new("L", (size[0] * SUPERSAMPLE, size[1] * SUPERSAMPLE), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box(rect), radius=sc(radius), fill=255)
    return mask


def vertical_gradient(size: tuple[int, int], top: str | tuple[int, ...],
                      bottom: str | tuple[int, ...]) -> Image.Image:
    w, h = size[0] * SUPERSAMPLE, size[1] * SUPERSAMPLE
    top_c, bottom_c = rgba(top), rgba(bottom)
    result = Image.new("RGBA", (w, h))
    draw = ImageDraw.Draw(result)
    for y in range(h):
        t = y / max(1, h - 1)
        c = tuple(round(top_c[i] * (1 - t) + bottom_c[i] * t) for i in range(4))
        draw.line((0, y, w, y), fill=c)
    return result


def composite_masked(dst: Image.Image, src: Image.Image, mask: Image.Image) -> None:
    dst.alpha_composite(Image.composite(src, Image.new("RGBA", src.size, TRANSPARENT), mask))


def add_shadow(dst: Image.Image, mask: Image.Image, blur: float = SHADOW_BLUR,
               alpha: int = SHADOW_ALPHA, offset: tuple[float, float] = (0, 2)) -> None:
    shifted = Image.new("L", mask.size, 0)
    shifted.paste(mask, (sc(offset[0]), sc(offset[1])))
    blurred = shifted.filter(ImageFilter.GaussianBlur(sc(blur)))
    shadow = Image.new("RGBA", dst.size, rgba(BLACK, alpha))
    shadow.putalpha(blurred.point(lambda a: a * alpha // 255))
    dst.alpha_composite(shadow)


def rounded_outline(draw: ImageDraw.ImageDraw, rect: tuple[float, float, float, float],
                    radius: float, fill: str | tuple[int, ...], width: float) -> None:
    draw.rounded_rectangle(box(rect), radius=sc(radius), outline=rgba(fill), width=sc(width))


def downsample(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    return image.resize(size, Image.Resampling.LANCZOS).convert("RGBA")


def mirror_from_top_left(image: Image.Image) -> Image.Image:
    """Make an even-sized image exactly four-way symmetric."""
    width, height = image.size
    if width % 2 or height % 2:
        raise ValueError("Exact quadrant mirroring requires even dimensions")
    quadrant = image.crop((0, 0, width // 2, height // 2))
    result = Image.new("RGBA", image.size, TRANSPARENT)
    result.paste(quadrant, (0, 0))
    result.paste(quadrant.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (width // 2, 0))
    result.paste(quadrant.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, height // 2))
    result.paste(quadrant.transpose(Image.Transpose.ROTATE_180), (width // 2, height // 2))
    return result


def srgb_profile() -> bytes:
    return ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()


SRGB_PROFILE = srgb_profile()


def save_png(image: Image.Image, name: str) -> Path:
    path = OUTPUT_DIR / name
    image.save(path, "PNG", optimize=True, compress_level=9, icc_profile=SRGB_PROFILE)
    return path


# ---------------------------------------------------------------------------
# Nine-patch frames and panels
# ---------------------------------------------------------------------------

def panel_texture(kind: str) -> Image.Image:
    size = (PANEL_SIZE, PANEL_SIZE)
    inset = 12
    rect = (inset, inset, PANEL_SIZE - inset - 1, PANEL_SIZE - inset - 1)
    mask = rounded_mask(size, rect, PANEL_RADIUS)
    image = canvas(size)
    # A centered shadow keeps square nine-patches pixel-symmetric.
    add_shadow(image, mask, blur=8, alpha=98, offset=(0, 0))

    if kind == "frame_gold":
        pass
    elif kind == "glass":
        fill = vertical_gradient(size, rgba(PANEL_BG, 230), rgba(PAGE_BG, 242))
        composite_masked(image, fill, mask)
    elif kind == "emerald":
        fill = vertical_gradient(size, rgba(EMERALD, 246), rgba(DEEP_EMERALD, 250))
        composite_masked(image, fill, mask)
    elif kind == "teal":
        fill = vertical_gradient(size, rgba("#174638", 246), rgba(DEEP_EMERALD, 250))
        composite_masked(image, fill, mask)
    elif kind == "danger":
        fill = vertical_gradient(size, rgba("#2e1815", 245), rgba(PANEL_BG, 248))
        composite_masked(image, fill, mask)
    else:
        raise ValueError(kind)

    draw = ImageDraw.Draw(image)
    border = ACTIVE_TEAL if kind == "teal" else DANGER_CORAL if kind == "danger" else GOLD
    bright = blend(border, IVORY, 0.35)

    # Double line frame: strong outer hairline, dim inner hairline.
    rounded_outline(draw, rect, PANEL_RADIUS, rgba(border, 236), GOLD_LINE_WIDTH)
    inner_rect = tuple(v + 5 if i < 2 else v - 5 for i, v in enumerate(rect))
    rounded_outline(draw, inner_rect, PANEL_RADIUS - 5, rgba(bright, 116), 1)

    # Soft inner highlight on top/left.  It stays within the fixed corners.
    if kind != "frame_gold":
        highlight = Image.new("RGBA", image.size, TRANSPARENT)
        hd = ImageDraw.Draw(highlight)
        hd.arc(box((inset + 5, inset + 5, PANEL_SIZE - inset - 6, PANEL_SIZE - inset - 6)),
               190, 345, fill=rgba(BRIGHT_GOLD, INNER_GLOW_ALPHA), width=sc(3))
        highlight = highlight.filter(ImageFilter.GaussianBlur(sc(1.2)))
        image.alpha_composite(highlight)

    result = downsample(image, size)
    return mirror_from_top_left(result) if kind == "frame_gold" else result


def make_panels() -> list[Path]:
    output = []
    for kind in ("frame_gold", "glass", "emerald", "teal", "danger"):
        stem = kind if kind == "frame_gold" else f"panel_{kind}"
        name = f"{stem}_128_m{PANEL_PATCH_MARGIN}.png"
        output.append(save_png(panel_texture(kind), name))
    return output


# ---------------------------------------------------------------------------
# Button backgrounds
# ---------------------------------------------------------------------------

def state_colors(style: ButtonStyle, state: str) -> tuple[tuple[int, ...], ...]:
    top, bottom, border, inner = map(rgba, (style.top, style.bottom, style.border, style.inner))
    if state == "hover":
        top = blend(top, IVORY, 0.11)
        bottom = blend(bottom, IVORY, 0.06)
        border = blend(border, IVORY, 0.20)
    elif state == "pressed":
        top, bottom = blend(bottom, BLACK, 0.08), blend(top, BLACK, 0.18)
        border = blend(border, BLACK, 0.12)
    elif state == "disabled":
        top = blend(top, PAGE_BG, 0.58, 145)
        bottom = blend(bottom, PAGE_BG, 0.66, 145)
        border = blend(border, PAGE_BG, 0.56, 118)
        inner = blend(inner, PAGE_BG, 0.60, 76)
    return top, bottom, border, inner


def button_texture(variant: str, state: str) -> Image.Image:
    width, height = BUTTON_SIZE
    rect = (10, 10, width - 11, height - 13)
    top, bottom, border, inner = state_colors(BUTTON_STYLES[variant], state)
    mask = rounded_mask(BUTTON_SIZE, rect, BUTTON_RADIUS)
    image = canvas(BUTTON_SIZE)
    add_shadow(image, mask, blur=6, alpha=80 if state != "disabled" else 36,
               offset=(0, 3))
    composite_masked(image, vertical_gradient(BUTTON_SIZE, top, bottom), mask)

    # A restrained glass sheen; no neon bloom.
    sheen = Image.new("RGBA", image.size, TRANSPARENT)
    sheen_mask = rounded_mask(BUTTON_SIZE, (12, 12, width - 13, height * 0.54),
                              BUTTON_RADIUS - 2)
    sheen_layer = vertical_gradient(BUTTON_SIZE, rgba(IVORY, 32), rgba(IVORY, 0))
    sheen.alpha_composite(Image.composite(sheen_layer, Image.new("RGBA", image.size), sheen_mask))
    image.alpha_composite(sheen)

    draw = ImageDraw.Draw(image)
    rounded_outline(draw, rect, BUTTON_RADIUS, border, 2)
    rounded_outline(draw, (15, 15, width - 16, height - 18), BUTTON_RADIUS - 5, inner, 1)
    return downsample(image, BUTTON_SIZE)


def icon_button_texture(variant: str, state: str) -> Image.Image:
    size = (ICON_BUTTON_SIZE, ICON_BUTTON_SIZE)
    rect = (9, 9, ICON_BUTTON_SIZE - 10, ICON_BUTTON_SIZE - 10)
    top, bottom, border, inner = state_colors(BUTTON_STYLES[variant], state)
    mask = rounded_mask(size, rect, 48)
    image = canvas(size)
    add_shadow(image, mask, blur=5, alpha=75 if state != "disabled" else 30,
               offset=(0, 2))
    composite_masked(image, vertical_gradient(size, top, bottom), mask)
    draw = ImageDraw.Draw(image)
    rounded_outline(draw, rect, 48, border, 2)
    rounded_outline(draw, (14, 14, 97, 97), 43, inner, 1)
    return downsample(image, size)


def make_buttons() -> list[Path]:
    output = []
    for variant in BUTTON_STYLES:
        for state in BUTTON_STATES:
            output.append(save_png(
                button_texture(variant, state),
                f"button_{variant}_{state}_320x112_m40.png",
            ))
    for variant in ("ghost", "gold", "teal", "danger"):
        for state in BUTTON_STATES:
            output.append(save_png(
                icon_button_texture(variant, state),
                f"icon_button_{variant}_{state}_112.png",
            ))
    return output


# ---------------------------------------------------------------------------
# Path-only icons
# ---------------------------------------------------------------------------

class IconPen:
    def __init__(self, color: str) -> None:
        self.image = canvas((ICON_SIZE, ICON_SIZE))
        self.draw = ImageDraw.Draw(self.image)
        self.color = rgba(color)
        self.dim = blend(color, DARK_GOLD, 0.35)
        self.w = sc(ICON_LINE_WIDTH)

    def line(self, xy: list[tuple[float, float]], width: float = ICON_LINE_WIDTH,
             fill: tuple[int, ...] | None = None, joint: str = "curve") -> None:
        self.draw.line(points(xy), fill=fill or self.color, width=sc(width), joint=joint)

    def ellipse(self, rect: tuple[float, float, float, float], width: float = ICON_LINE_WIDTH,
                fill: tuple[int, ...] | None = None) -> None:
        self.draw.ellipse(box(rect), outline=fill or self.color, width=sc(width))

    def rect(self, rect: tuple[float, float, float, float], radius: float = 0,
             width: float = ICON_LINE_WIDTH, fill: tuple[int, ...] | None = None) -> None:
        self.draw.rounded_rectangle(box(rect), radius=sc(radius), outline=fill or self.color,
                                    width=sc(width))

    def polygon(self, xy: list[tuple[float, float]], fill: tuple[int, ...] | None = None) -> None:
        self.draw.polygon(points(xy), fill=fill or self.color)

    def glow(self) -> None:
        alpha = self.image.getchannel("A")
        glow_alpha = alpha.filter(ImageFilter.GaussianBlur(sc(2.0))).point(lambda a: a * 45 // 255)
        glow = Image.new("RGBA", self.image.size, rgba(self.color, 45))
        glow.putalpha(glow_alpha)
        glow.alpha_composite(self.image)
        self.image = glow


def draw_suit(p: IconPen, name: str, cx: float = 48, cy: float = 47,
              scale: float = 1.0) -> None:
    c = p.color
    if name == "heart":
        p.polygon([(cx, cy + 25 * scale), (cx - 27 * scale, cy - 3 * scale),
                   (cx - 24 * scale, cy - 17 * scale), (cx - 13 * scale, cy - 24 * scale),
                   (cx, cy - 13 * scale), (cx + 13 * scale, cy - 24 * scale),
                   (cx + 24 * scale, cy - 17 * scale), (cx + 27 * scale, cy - 3 * scale)], c)
    elif name == "diamond":
        p.polygon([(cx, cy - 32 * scale), (cx + 25 * scale, cy),
                   (cx, cy + 32 * scale), (cx - 25 * scale, cy)], c)
    elif name == "club":
        r = 14 * scale
        p.draw.ellipse(box((cx - r, cy - 27 * scale - r, cx + r, cy - 27 * scale + r)), fill=c)
        p.draw.ellipse(box((cx - 22 * scale - r, cy - r, cx - 22 * scale + r, cy + r)), fill=c)
        p.draw.ellipse(box((cx + 22 * scale - r, cy - r, cx + 22 * scale + r, cy + r)), fill=c)
        p.polygon([(cx - 7 * scale, cy), (cx + 7 * scale, cy),
                   (cx + 12 * scale, cy + 31 * scale), (cx - 12 * scale, cy + 31 * scale)], c)
    elif name == "spade":
        p.polygon([(cx, cy - 33 * scale), (cx - 28 * scale, cy - 1 * scale),
                   (cx - 24 * scale, cy + 15 * scale), (cx - 10 * scale, cy + 20 * scale),
                   (cx, cy + 10 * scale), (cx + 10 * scale, cy + 20 * scale),
                   (cx + 24 * scale, cy + 15 * scale), (cx + 28 * scale, cy - 1 * scale)], c)
        p.polygon([(cx - 6 * scale, cy + 9 * scale), (cx + 6 * scale, cy + 9 * scale),
                   (cx + 12 * scale, cy + 32 * scale), (cx - 12 * scale, cy + 32 * scale)], c)


def draw_icon(name: str, color: str) -> Image.Image:
    p = IconPen(color)
    c, d = p.color, p.dim

    if name == "back":
        p.line([(72, 48), (24, 48), (44, 28)])
        p.line([(24, 48), (44, 68)])
    elif name == "close":
        p.line([(26, 26), (70, 70)], 6)
        p.line([(70, 26), (26, 70)], 6)
    elif name == "menu":
        for y in (28, 48, 68):
            p.line([(24, y), (72, y)], 6)
    elif name == "home":
        p.line([(19, 46), (48, 20), (77, 46)])
        p.line([(27, 42), (27, 75), (69, 75), (69, 42)])
        p.rect((42, 55, 54, 75), 2, 4)
    elif name == "tables":
        p.ellipse((18, 28, 78, 68), 5)
        p.ellipse((25, 35, 71, 61), 3, d)
        p.line([(25, 62), (20, 77)], 5)
        p.line([(71, 62), (76, 77)], 5)
    elif name == "shop":
        p.line([(18, 35), (78, 35)], 4)
        p.polygon([(22, 35), (29, 20), (67, 20), (74, 35)], d)
        p.rect((23, 35, 73, 76), 4, 5)
        p.rect((41, 51, 56, 76), 2, 4)
    elif name == "profile":
        p.ellipse((36, 17, 60, 41), 5)
        p.draw.arc(box((22, 38, 74, 81)), 195, 345, fill=c, width=p.w)
        p.line([(25, 70), (25, 78), (71, 78), (71, 70)])
    elif name == "trophy":
        p.rect((32, 18, 64, 50), 4, 5)
        p.draw.arc(box((16, 22, 39, 51)), 75, 285, fill=c, width=p.w)
        p.draw.arc(box((57, 22, 80, 51)), 255, 105, fill=c, width=p.w)
        p.line([(48, 50), (48, 67)], 5)
        p.line([(35, 68), (61, 68)], 5)
        p.line([(29, 77), (67, 77)], 5)
    elif name == "history":
        p.draw.arc(box((18, 18, 78, 78)), 45, 330, fill=c, width=p.w)
        p.polygon([(18, 28), (19, 46), (34, 36)], c)
        p.line([(48, 31), (48, 50), (61, 58)], 5)
    elif name == "settings":
        for angle in range(0, 360, 45):
            a = math.radians(angle)
            x, y = 48 + math.cos(a) * 29, 48 + math.sin(a) * 29
            p.line([(48 + math.cos(a) * 22, 48 + math.sin(a) * 22), (x, y)], 8)
        p.ellipse((26, 26, 70, 70), 5)
        p.ellipse((40, 40, 56, 56), 4)
    elif name == "cards":
        p.rect((18, 24, 57, 75), 5, 5, d)
        p.rect((36, 18, 75, 69), 5, 5)
        p.polygon([(55, 30), (61, 38), (55, 46), (49, 38)], c)
    elif name == "chip":
        p.ellipse((17, 17, 79, 79), 6)
        p.ellipse((28, 28, 68, 68), 4, d)
        for angle in range(0, 360, 45):
            a = math.radians(angle)
            p.line([(48 + 22 * math.cos(a), 48 + 22 * math.sin(a)),
                    (48 + 29 * math.cos(a), 48 + 29 * math.sin(a))], 6)
    elif name == "lock":
        # Closed shackle: both legs overlap the lock body.  The previous arc
        # stopped above the body and read as an unlocked padlock at 96 px.
        p.draw.arc(box((31, 14, 65, 50)), 180, 360, fill=c, width=p.w)
        p.line([(31, 32), (31, 43)], 5)
        p.line([(65, 32), (65, 43)], 5)
        p.rect((24, 39, 72, 78), 7, 5)
        p.ellipse((44, 53, 52, 61), 3)
        p.line([(48, 60), (48, 67)], 4)
    elif name == "check":
        p.line([(20, 49), (39, 68), (76, 27)], 7)
    elif name == "plus":
        p.line([(20, 48), (76, 48)], 7)
        p.line([(48, 20), (48, 76)], 7)
    elif name == "minus":
        p.line([(20, 48), (76, 48)], 7)
    elif name in ("sound_on", "sound_off"):
        p.polygon([(20, 40), (34, 40), (50, 27), (50, 69), (34, 56), (20, 56)], c)
        if name == "sound_on":
            p.draw.arc(box((43, 31, 69, 65)), 290, 70, fill=c, width=sc(4))
            p.draw.arc(box((44, 21, 82, 75)), 292, 68, fill=c, width=sc(4))
        else:
            p.line([(59, 38), (77, 58)], 5)
            p.line([(77, 38), (59, 58)], 5)
    elif name == "music":
        p.line([(39, 26), (72, 20), (72, 59)], 5)
        p.line([(39, 26), (39, 67)], 5)
        p.line([(39, 36), (72, 30)], 4)
        p.draw.ellipse(box((21, 59, 42, 76)), fill=c)
        p.draw.ellipse(box((54, 51, 75, 68)), fill=c)
    elif name == "gift":
        p.rect((18, 38, 78, 76), 4, 5)
        p.rect((15, 30, 81, 43), 3, 5)
        p.line([(48, 31), (48, 76)], 5)
        p.draw.arc(box((25, 14, 49, 36)), 170, 350, fill=c, width=p.w)
        p.draw.arc(box((47, 14, 71, 36)), 190, 10, fill=c, width=p.w)
    elif name == "info":
        p.ellipse((18, 18, 78, 78), 5)
        p.ellipse((44, 31, 52, 39), 2)
        p.line([(48, 47), (48, 66)], 6)
    elif name == "warning":
        p.line([(48, 17), (16, 76), (80, 76), (48, 17)], 5)
        p.line([(48, 36), (48, 57)], 6)
        p.ellipse((44, 64, 52, 72), 2)
    elif name == "refresh":
        p.draw.arc(box((19, 19, 77, 77)), 35, 205, fill=c, width=p.w)
        p.draw.arc(box((19, 19, 77, 77)), 215, 385, fill=c, width=p.w)
        p.polygon([(68, 18), (79, 34), (60, 35)], c)
        p.polygon([(28, 78), (17, 62), (36, 61)], c)
    elif name == "play":
        p.polygon([(31, 20), (76, 48), (31, 76)], c)
    elif name == "pause":
        p.draw.rounded_rectangle(box((27, 20, 42, 76)), radius=sc(3), fill=c)
        p.draw.rounded_rectangle(box((54, 20, 69, 76)), radius=sc(3), fill=c)
    elif name in ("heart", "diamond", "club", "spade"):
        draw_suit(p, name)
    else:
        raise ValueError(name)

    p.glow()
    return downsample(p.image, (ICON_SIZE, ICON_SIZE))


def make_icons() -> list[Path]:
    output = []
    for name in ICON_NAMES:
        output.append(save_png(draw_icon(name, BRIGHT_GOLD), f"icon_{name}_gold_96.png"))
    for name in ACTIVE_ICON_NAMES:
        output.append(save_png(draw_icon(name, ACTIVE_TEAL), f"icon_{name}_active_96.png"))
    for name in DANGER_ICON_NAMES:
        output.append(save_png(draw_icon(name, DANGER_CORAL), f"icon_{name}_danger_96.png"))
    return output


# ---------------------------------------------------------------------------
# Ornaments and reusable poker decorations
# ---------------------------------------------------------------------------

def ornament_title_divider() -> Image.Image:
    size = (512, 40)
    image = canvas(size)
    draw = ImageDraw.Draw(image)
    cy = 20
    # Twin tapered lines, with a central diamond and two small beads.
    for x1, x2 in ((22, 220), (292, 490)):
        draw.line(box((x1, cy - 2, x2, cy - 2)), fill=rgba(DARK_GOLD, 160), width=sc(1))
        draw.line(box((x1 + 18, cy + 2, x2 - 18, cy + 2)), fill=rgba(GOLD, 190), width=sc(1))
    draw.polygon(points([(256, 8), (270, 20), (256, 32), (242, 20)]), fill=rgba(GOLD))
    draw.polygon(points([(256, 13), (264, 20), (256, 27), (248, 20)]), fill=rgba(BRIGHT_GOLD))
    for x in (226, 286):
        draw.ellipse(box((x - 3, cy - 3, x + 3, cy + 3)), fill=rgba(GOLD))
    return downsample(image, size)


def ornament_divider(vertical: bool = False) -> Image.Image:
    size = (8, 512) if vertical else (512, 8)
    image = canvas(size)
    draw = ImageDraw.Draw(image)
    if vertical:
        for y in range(sc(size[1])):
            distance = abs(y / SUPERSAMPLE - size[1] / 2) / (size[1] / 2)
            alpha = round(150 * (1 - distance) ** 0.65)
            draw.point((sc(3), y), fill=rgba(GOLD, alpha))
            draw.point((sc(4), y), fill=rgba(BRIGHT_GOLD, alpha // 2))
    else:
        for x in range(sc(size[0])):
            distance = abs(x / SUPERSAMPLE - size[0] / 2) / (size[0] / 2)
            alpha = round(150 * (1 - distance) ** 0.65)
            draw.point((x, sc(3)), fill=rgba(GOLD, alpha))
            draw.point((x, sc(4)), fill=rgba(BRIGHT_GOLD, alpha // 2))
    return downsample(image, size)


def ornament_corner() -> Image.Image:
    size = (128, 128)
    image = canvas(size)
    draw = ImageDraw.Draw(image)
    # Top-left master; rotated copies are generated without re-rasterizing.
    draw.arc(box((12, 12, 105, 105)), 180, 270, fill=rgba(GOLD, 220), width=sc(2))
    draw.arc(box((22, 22, 87, 87)), 180, 270, fill=rgba(BRIGHT_GOLD, 130), width=sc(1))
    draw.line(points([(12, 62), (12, 19), (62, 19)]), fill=rgba(GOLD), width=sc(2), joint="curve")
    draw.polygon(points([(12, 9), (22, 19), (12, 29), (2, 19)]), fill=rgba(BRIGHT_GOLD))
    draw.polygon(points([(52, 13), (64, 19), (52, 25)]), fill=rgba(GOLD))
    draw.arc(box((28, 27, 83, 83)), 183, 267, fill=rgba(DARK_GOLD, 180), width=sc(2))
    return downsample(image, size)


def avatar_ring() -> Image.Image:
    size = (256, 256)
    image = canvas(size)
    mask = Image.new("L", image.size, 0)
    md = ImageDraw.Draw(mask)
    md.ellipse(box((18, 18, 238, 238)), fill=255)
    add_shadow(image, mask, blur=9, alpha=100, offset=(0, 3))
    draw = ImageDraw.Draw(image)
    draw.ellipse(box((18, 18, 238, 238)), outline=rgba(DARK_GOLD), width=sc(8))
    draw.ellipse(box((23, 23, 233, 233)), outline=rgba(BRIGHT_GOLD), width=sc(3))
    draw.ellipse(box((31, 31, 225, 225)), outline=rgba(GOLD, 120), width=sc(2))
    for angle in range(0, 360, 45):
        a = math.radians(angle)
        cx, cy = 128 + 108 * math.cos(a), 128 + 108 * math.sin(a)
        diamond = [(cx, cy - 5), (cx + 5, cy), (cx, cy + 5), (cx - 5, cy)]
        draw.polygon(points(diamond), fill=rgba(BRIGHT_GOLD))
    return downsample(image, size)


def poker_chip() -> Image.Image:
    size = (256, 256)
    image = canvas(size)
    mask = rounded_mask(size, (20, 20, 236, 236), 108)
    add_shadow(image, mask, blur=10, alpha=110, offset=(0, 4))
    composite_masked(image, vertical_gradient(size, EMERALD, DEEP_EMERALD), mask)
    draw = ImageDraw.Draw(image)
    draw.ellipse(box((20, 20, 236, 236)), outline=rgba(GOLD), width=sc(6))
    draw.ellipse(box((45, 45, 211, 211)), outline=rgba(BRIGHT_GOLD, 160), width=sc(3))
    draw.ellipse(box((68, 68, 188, 188)), outline=rgba(DARK_GOLD), width=sc(4))
    for angle in range(0, 360, 45):
        a = math.radians(angle)
        tangent = (-math.sin(a), math.cos(a))
        inner = (128 + 84 * math.cos(a), 128 + 84 * math.sin(a))
        outer = (128 + 105 * math.cos(a), 128 + 105 * math.sin(a))
        poly = [
            (inner[0] + tangent[0] * 10, inner[1] + tangent[1] * 10),
            (outer[0] + tangent[0] * 14, outer[1] + tangent[1] * 14),
            (outer[0] - tangent[0] * 14, outer[1] - tangent[1] * 14),
            (inner[0] - tangent[0] * 10, inner[1] - tangent[1] * 10),
        ]
        draw.polygon(points(poly), fill=rgba(BRIGHT_GOLD))
    # Text-free suit mark in the center.
    center_pen = IconPen(BRIGHT_GOLD)
    draw_suit(center_pen, "diamond", 48, 48, 0.55)
    center = center_pen.image.resize((96 * SUPERSAMPLE, 96 * SUPERSAMPLE))
    image.alpha_composite(center, (sc(80), sc(80)))
    return downsample(image, size)


def slider_grabber(highlight: bool = False) -> Image.Image:
    """Round slider knob.

    Godot's built-in grabber is ~20px, which lands around 7pt once the
    1080x2340 design canvas is mapped onto a phone screen -- far below the
    44pt touch target the design brief requires.  This one is 64px.
    """
    size = (SLIDER_GRABBER_SIZE, SLIDER_GRABBER_SIZE)
    outer = (6, 6, SLIDER_GRABBER_SIZE - 7, SLIDER_GRABBER_SIZE - 7)
    radius = SLIDER_GRABBER_SIZE // 2
    image = canvas(size)
    mask = rounded_mask(size, outer, radius)
    add_shadow(image, mask, blur=6, alpha=120, offset=(0, 2))
    top = BRIGHT_GOLD if highlight else GOLD
    bottom = GOLD if highlight else DARK_GOLD
    composite_masked(image, vertical_gradient(size, top, bottom), mask)
    draw = ImageDraw.Draw(image)
    draw.ellipse(box(outer), outline=rgba(BRIGHT_GOLD), width=sc(3))
    draw.ellipse(box((18, 18, SLIDER_GRABBER_SIZE - 19, SLIDER_GRABBER_SIZE - 19)),
                 outline=rgba(DEEP_EMERALD, 150), width=sc(2))
    return downsample(image, size)


def make_ornaments() -> list[Path]:
    output = [
        save_png(ornament_title_divider(), "ornament_title_divider_512x40.png"),
        save_png(ornament_divider(False), "ornament_divider_h_512x8.png"),
        save_png(ornament_divider(True), "ornament_divider_v_8x512.png"),
        save_png(avatar_ring(), "ornament_avatar_ring_256.png"),
        save_png(poker_chip(), "ornament_poker_chip_256.png"),
        save_png(slider_grabber(False), "slider_grabber_64.png"),
        save_png(slider_grabber(True), "slider_grabber_hl_64.png"),
    ]
    corner = ornament_corner()
    output.append(save_png(corner, "ornament_corner_tl_128.png"))
    output.append(save_png(corner.transpose(Image.Transpose.FLIP_LEFT_RIGHT),
                           "ornament_corner_tr_128.png"))
    output.append(save_png(corner.transpose(Image.Transpose.FLIP_TOP_BOTTOM),
                           "ornament_corner_bl_128.png"))
    output.append(save_png(corner.transpose(Image.Transpose.ROTATE_180),
                           "ornament_corner_br_128.png"))
    return output


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------

def png_chunks(path: Path) -> set[bytes]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a PNG: {path}")
    chunks: set[bytes] = set()
    offset = 8
    while offset + 12 <= len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + length]
        expected = struct.unpack(">I", data[offset + 8 + length:offset + 12 + length])[0]
        actual = zlib.crc32(kind + payload) & 0xFFFFFFFF
        if actual != expected:
            raise ValueError(f"Bad PNG CRC in {path.name}: {kind!r}")
        chunks.add(kind)
        offset += 12 + length
        if kind == b"IEND":
            break
    return chunks


def validate(paths: list[Path]) -> None:
    if len(paths) != len(set(paths)):
        raise ValueError("Duplicate output paths")
    for path in paths:
        with Image.open(path) as image:
            image.load()
            if image.mode != "RGBA":
                raise ValueError(f"{path.name}: expected RGBA, got {image.mode}")
            extrema = image.getchannel("A").getextrema()
            if extrema[0] == 255:
                raise ValueError(f"{path.name}: missing useful alpha channel")
            if "icc_profile" not in image.info:
                raise ValueError(f"{path.name}: missing embedded sRGB profile")
        chunks = png_chunks(path)
        if b"iCCP" not in chunks:
            raise ValueError(f"{path.name}: missing iCCP PNG chunk")

    # The master transparent gold frame must be exactly mirrored.  This is the
    # texture where pixel symmetry matters most for nine-patch corners.
    frame_path = OUTPUT_DIR / f"frame_gold_128_m{PANEL_PATCH_MARGIN}.png"
    with Image.open(frame_path) as frame:
        alpha = frame.getchannel("A")
        if ImageChops.difference(alpha, alpha.transpose(Image.Transpose.FLIP_LEFT_RIGHT)).getbbox():
            raise ValueError("Gold frame alpha is not horizontally symmetric")
        if ImageChops.difference(alpha, alpha.transpose(Image.Transpose.FLIP_TOP_BOTTOM)).getbbox():
            raise ValueError("Gold frame alpha is not vertically symmetric")


def main() -> int:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    generated = make_panels() + make_buttons() + make_icons() + make_ornaments()
    validate(generated)
    print(f"Generated and validated {len(generated)} RGBA sRGB PNGs in {OUTPUT_DIR}")
    print(f"Panel margins: {PANEL_PATCH_MARGIN}px on all sides")
    print(f"Button margins (L/T/R/B): {BUTTON_PATCH_MARGIN}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
