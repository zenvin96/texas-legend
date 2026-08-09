#!/usr/bin/env python3
"""Generate and post-process the photorealistic poker art asset set.

The OpenAI API key is read only from ``OPENAI_API_KEY``.  The default model is
``gpt-image-2`` and can be changed with ``OPENAI_IMAGE_MODEL`` or ``--model``.

Examples::

    python3 tools/gen_art_assets.py --dry-run
    python3 tools/gen_art_assets.py
    python3 tools/gen_art_assets.py --only avatar_03 --force
    python3 tools/gen_art_assets.py --only backgrounds
    python3 tools/gen_art_assets.py --validate-only

Dependencies: Pillow and the official ``openai`` Python package.  Importing the
OpenAI package is delayed until a live generation is requested, so dry runs,
post-processing tests, and validation work without it.
"""

from __future__ import annotations

import argparse
import base64
from dataclasses import dataclass
from functools import lru_cache
from io import BytesIO
import json
import math
import os
from pathlib import Path
import sys
import time
from typing import Any
from urllib.request import urlopen

from PIL import Image, ImageCms, ImageDraw, ImageFilter, ImageOps


# ---------------------------------------------------------------------------
# Tunable generation and post-processing constants
# ---------------------------------------------------------------------------

ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = ROOT / "assets" / "generated" / "art"
MANIFEST_PATH = OUTPUT_DIR / "manifest.json"

DEFAULT_MODEL = os.environ.get("OPENAI_IMAGE_MODEL", "gpt-image-2")
DEFAULT_QUALITY = os.environ.get("OPENAI_IMAGE_QUALITY", "high")
API_ATTEMPTS = 3
API_RETRY_DELAYS = (2, 5)

AVATAR_API_SIZE = "1024x1024"
AVATAR_SIZE = (512, 512)
AVATAR_SAFE_MARGIN_PERCENT = 8
AVATAR_MASK_RADIUS = 256
AVATAR_FEATHER_PX = 2
AVATAR_CONTACT_THUMB = 120

BACKGROUND_API_SIZE = "1024x1536"
BACKGROUND_SIZE = (1080, 2340)
BACKGROUND_EDGE_BLUR = 28
BACKGROUND_BLEND_BAND = 56
BACKGROUND_SOLID_BLACK_FRACTION = 0.45
BACKGROUND_PREVIEW_SIZE = (270, 585)

TABLE_THUMB_API_SIZE = "1536x1024"
TABLE_THUMB_SIZE = (400, 240)
TABLE_THUMB_CONTACT_SIZE = (200, 120)

PAGE_BG = (13, 20, 20)
SRGB_PROFILE = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()

STYLE_SUFFIX = (
    "luxury casino aesthetic, deep emerald green and champagne gold palette, "
    "dark moody cinematic lighting, rich but not neon, photorealistic rendering, "
    "no text, no watermark, no UI elements"
)

GLOBAL_NEGATIVE = (
    "No words, letters, numbers, typography, signage, watermark, logo, brand mark, "
    "UI border, decorative frame, button, interface element, neon cyberpunk lighting, "
    "fluorescent colors, cartoon outlines, cards, chips, or people unless the named "
    "avatar subject explicitly requires one character."
)

AVATAR_COMMON = (
    "Use case: photorealistic-natural. Asset type: a small circular player avatar for a "
    "premium mobile poker game. Square close-up bust portrait or centered emblem, strictly "
    "front-facing and centered. The face, head, or object must occupy roughly 78 percent of "
    "the image and remain instantly recognizable at 120 pixels. Keep at least 8 percent safe "
    "padding on every side. No full body, no hands, no secondary subject, no busy scenery. "
    "Backdrop: a simple deep emerald-green to near-black radial gradient, darkest at the edge, "
    "opaque and free of objects. Large readable silhouette, crisp facial features or facets, "
    "realistic materials, soft champagne-gold rim light."
)

BACKGROUND_COMMON = (
    "Use case: photorealistic-natural. Asset type: full-screen background behind dense mobile "
    "game UI. Tall vertical composition. Keep all important visual elements concentrated in "
    "the middle half. Leave the top and bottom as broad, very dark, low-detail fields suitable "
    "for mirrored blurred extension. No focal detail in the outer top or bottom."
)

TABLE_THUMB_COMMON = (
    "Use case: photorealistic-natural. Asset type: landscape poker table thumbnail for a mobile "
    "lobby card. Three-quarter overhead view with slight perspective, showing the near half of "
    "one table. Center the table and allow a few pixels of safe crop on all sides. No built-in "
    "frame or border. Empty scene: no players, no people, no hands, no cards, no poker chips."
)


# Each image has its own editable prompt entry.  Common composition rules and
# STYLE_SUFFIX are appended by full_prompt() so one edit cannot accidentally
# make the three groups drift apart.
PROMPT_TABLE: dict[str, str] = {
    "avatar_01": (
        "A friendly young adult man with a warm genuine smile, neat dark hair, and a relaxed "
        "deep-green casual suit jacket over an ivory shirt, front-facing half-bust portrait."
    ),
    "avatar_02": (
        "A cool adult man wearing sleek dark sunglasses and a tailored black shirt, controlled "
        "stern expression, strong jawline, front-facing half-bust portrait."
    ),
    "avatar_03": (
        "A weathered middle-aged cowboy wearing a wide-brimmed dark felt cowboy hat, short rugged "
        "stubble, sun-worn realistic skin, calm confident expression, front-facing close portrait."
    ),
    "avatar_04": (
        "An anthropomorphic red fox head and upper chest, realistic russet fur, tailored dark "
        "emerald waistcoat, alert ears, sly intelligent expression, centered portrait."
    ),
    "avatar_05": (
        "An anthropomorphic giant panda head and upper chest, realistic black-and-white fur, "
        "gentle good-natured expression, small champagne-gold bow tie, centered portrait."
    ),
    "avatar_06": (
        "An anthropomorphic Bengal tiger head and upper chest, realistic striped fur, dignified "
        "commanding expression, luminous natural golden eyes, centered frontal portrait."
    ),
    "avatar_07": (
        "An anthropomorphic adult male lion head and upper chest, thick detailed mane, regal calm "
        "expression and kingly presence, centered frontal portrait."
    ),
    "avatar_08": (
        "A frontal Eastern golden dragon head and upper neck, symmetrical long horns and whiskers, "
        "finely layered scales with restrained metallic gold reflections, imposing centered portrait."
    ),
    "avatar_09": (
        "A single three-dimensional royal gold crown emblem, balanced symmetrical silhouette, "
        "polished and subtly aged gold, inset emerald gemstones without inscriptions, centered object."
    ),
    "avatar_10": (
        "An elegant adult gentleman wearing a tall black top hat, formal black tailcoat, ivory shirt, "
        "champagne-gold monocle, refined composed expression, front-facing half-bust portrait."
    ),
    "avatar_11": (
        "A sophisticated poker joker character with a sly smile, realistic theatrical face, ornate "
        "but restrained jewel-tone jester cap with small bells, emerald burgundy and muted gold fabric, "
        "front-facing close portrait; not cartoonish and not frightening."
    ),
    "avatar_12": (
        "A single three-dimensional precision-cut diamond emblem, large clean faceted silhouette, "
        "realistic cool white refraction with subtle emerald and champagne-gold highlights, centered object."
    ),
    "lobby_background": (
        "Empty luxury private poker lounge at night, viewed from the center of the room. "
        "Floor-to-ceiling windows with a blurred distant city skyline, heavy dark green velvet "
        "curtains at both sides, warm brass table lamps glowing softly at the far left and right "
        "edges, dark polished floor with soft reflections in the lower third, deep shadows at the "
        "top and bottom, completely empty center with nothing in it, shallow depth of field, every "
        "environmental detail softly out of focus. No furniture or objects in the central UI area."
    ),
    "table_background": (
        "Top-down overhead view of one long vertical oval poker table, deep emerald green felt with "
        "subtle fabric texture, dark polished walnut wood rail, brushed champagne-gold trim inlay and "
        "small brass studs. The clean elongated oval fills the vertical frame and is surrounded by "
        "pure black. Soft overhead spotlight on the empty center of the felt, subtle vignette at the "
        "corners. Absolutely no cards, no chips and no players on or around the table."
    ),
    "table_thumb_rookie": (
        "A modest small green felt poker table with a plain worn wooden rail beneath one simple hanging "
        "lamp, subdued dark lighting, humble private back-room atmosphere, minimal decoration."
    ),
    "table_thumb_beginner": (
        "A tidy green felt poker table with a well-finished wood rail and one very thin champagne-gold "
        "inlay, cleaner materials and slightly brighter warm overhead lighting than a modest starter table."
    ),
    "table_thumb_intermediate": (
        "A deep emerald felt poker table with polished dark wood and substantial brushed brass rail "
        "details, softly visible silhouettes of premium leather chairs in the background, refined warm light."
    ),
    "table_thumb_advanced": (
        "A dark emerald felt poker table with abundant tasteful gilded carved ornament across the rail, "
        "rich craftsmanship, warm crystal chandelier bokeh glowing in the softly blurred background."
    ),
    "table_thumb_master": (
        "An exceptionally luxurious black-and-gold felt poker table with veined dark marble and elaborate "
        "gilded rail, crystal chandeliers and heavy gold-toned velvet drapes softly blurred behind it, "
        "the unmistakable highest tier while remaining tasteful and dark."
    ),
}


@dataclass(frozen=True)
class AssetSpec:
    key: str
    filename: str
    group: str
    purpose: str
    api_size: str
    final_size: tuple[int, int]


AVATAR_SPECS = tuple(
    AssetSpec(
        key=f"avatar_{index:02d}",
        filename=f"avatar_{index:02d}.png",
        group="avatars",
        purpose="Player-seat and shop avatar; circular alpha-masked portrait",
        api_size=AVATAR_API_SIZE,
        final_size=AVATAR_SIZE,
    )
    for index in range(1, 13)
)

BACKGROUND_SPECS = (
    AssetSpec(
        "lobby_background", "lobby_background.png", "backgrounds",
        "Soft-focus lobby backdrop behind dense runtime UI", BACKGROUND_API_SIZE, BACKGROUND_SIZE,
    ),
    AssetSpec(
        "table_background", "table_background.png", "backgrounds",
        "Clean vertical poker-table playfield backdrop", BACKGROUND_API_SIZE, BACKGROUND_SIZE,
    ),
)

TABLE_THUMB_SPECS = tuple(
    AssetSpec(
        key=f"table_thumb_{tier}",
        filename=f"table_thumb_{tier}.png",
        group="table_thumbs",
        purpose=f"Lobby table-card thumbnail for the {tier} tier",
        api_size=TABLE_THUMB_API_SIZE,
        final_size=TABLE_THUMB_SIZE,
    )
    for tier in ("rookie", "beginner", "intermediate", "advanced", "master")
)

ALL_SPECS = AVATAR_SPECS + BACKGROUND_SPECS + TABLE_THUMB_SPECS
SPEC_BY_KEY = {spec.key: spec for spec in ALL_SPECS}
if set(PROMPT_TABLE) != set(SPEC_BY_KEY):
    missing = sorted(set(SPEC_BY_KEY) - set(PROMPT_TABLE))
    extra = sorted(set(PROMPT_TABLE) - set(SPEC_BY_KEY))
    raise RuntimeError(f"Prompt/spec table mismatch; missing={missing}, extra={extra}")

PREVIEW_SPECS = {
    "contact_avatars.png": ((AVATAR_CONTACT_THUMB * 12, AVATAR_CONTACT_THUMB),
                            "One-row contact sheet at the in-game readability check size"),
    "preview_lobby_background.png": (BACKGROUND_PREVIEW_SIZE,
                                     "Quarter-scale full-frame lobby extension preview"),
    "preview_table_background.png": (BACKGROUND_PREVIEW_SIZE,
                                     "Quarter-scale full-frame table extension preview"),
    "contact_table_thumbs.png": ((TABLE_THUMB_CONTACT_SIZE[0] * 5,
                                  TABLE_THUMB_CONTACT_SIZE[1]),
                                 "One-row progression contact sheet from rookie to master"),
}


def full_prompt(spec: AssetSpec) -> str:
    if spec.group == "avatars":
        common = AVATAR_COMMON
    elif spec.group == "backgrounds":
        common = BACKGROUND_COMMON
    else:
        common = TABLE_THUMB_COMMON
    return " ".join((common, "Primary subject:", PROMPT_TABLE[spec.key], GLOBAL_NEGATIVE,
                     "Unified visual style:", STYLE_SUFFIX))


# ---------------------------------------------------------------------------
# API access
# ---------------------------------------------------------------------------

def openai_client() -> Any:
    api_key = os.environ.get("OPENAI_API_KEY")
    if not api_key:
        raise RuntimeError(
            "OPENAI_API_KEY is not set. Set it in the environment; never paste it into this script."
        )
    try:
        from openai import OpenAI
    except ImportError as exc:
        raise RuntimeError(
            "The official openai package is required for live generation. "
            "Install it with: python3 -m pip install openai"
        ) from exc
    return OpenAI(api_key=api_key)


def decode_response_image(item: Any) -> Image.Image:
    encoded = getattr(item, "b64_json", None)
    if encoded:
        payload = base64.b64decode(encoded)
    else:
        url = getattr(item, "url", None)
        if not url:
            raise RuntimeError("Image API response contained neither b64_json nor url")
        with urlopen(url, timeout=120) as response:  # URL is supplied by the Image API.
            payload = response.read()
    with Image.open(BytesIO(payload)) as image:
        image.load()
        return ImageOps.exif_transpose(image).convert("RGB")


def generate_source(client: Any, spec: AssetSpec, model: str, quality: str) -> Image.Image:
    prompt = full_prompt(spec)
    last_error: Exception | None = None
    for attempt in range(API_ATTEMPTS):
        try:
            response = client.images.generate(
                model=model,
                prompt=prompt,
                size=spec.api_size,
                quality=quality,
                output_format="png",
                n=1,
            )
            if not response.data:
                raise RuntimeError("Image API returned an empty data list")
            return decode_response_image(response.data[0])
        except Exception as exc:  # SDK exposes several transport/status exception classes.
            last_error = exc
            if attempt + 1 == API_ATTEMPTS:
                break
            delay = API_RETRY_DELAYS[min(attempt, len(API_RETRY_DELAYS) - 1)]
            print(f"  API attempt {attempt + 1} failed; retrying in {delay}s: {exc}",
                  file=sys.stderr)
            time.sleep(delay)
    raise RuntimeError(f"Generation failed for {spec.key} after {API_ATTEMPTS} attempts") from last_error


# ---------------------------------------------------------------------------
# Pillow post-processing
# ---------------------------------------------------------------------------

def save_png(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, "PNG", optimize=True, compress_level=9, icc_profile=SRGB_PROFILE)


@lru_cache(maxsize=4)
def circular_feather_mask(size: tuple[int, int], radius: float,
                          feather: float, supersample: int = 4) -> Image.Image:
    width, height = size
    high_size = (width * supersample, height * supersample)
    center_x = high_size[0] / 2.0
    center_y = high_size[1] / 2.0
    outer = radius * supersample
    inner = max(0.0, (radius - feather) * supersample)
    mask = Image.new("L", high_size, 0)
    pixels = mask.load()
    for y in range(high_size[1]):
        dy = y + 0.5 - center_y
        for x in range(high_size[0]):
            distance = math.hypot(x + 0.5 - center_x, dy)
            if distance <= inner:
                alpha = 255
            elif distance >= outer:
                alpha = 0
            else:
                t = (outer - distance) / max(1e-6, outer - inner)
                # Smoothstep avoids a visible slope change at both feather boundaries.
                alpha = round(255 * t * t * (3.0 - 2.0 * t))
            pixels[x, y] = alpha
    return mask.resize(size, Image.Resampling.LANCZOS)


def postprocess_avatar(source: Image.Image) -> Image.Image:
    image = ImageOps.fit(source.convert("RGB"), AVATAR_SIZE, method=Image.Resampling.LANCZOS,
                         centering=(0.5, 0.5)).convert("RGBA")
    mask = circular_feather_mask(AVATAR_SIZE, AVATAR_MASK_RADIUS, AVATAR_FEATHER_PX)
    image.putalpha(mask)
    assert image.size == AVATAR_SIZE
    assert image.mode == "RGBA"
    assert image.getpixel((0, 0))[3] == 0
    assert image.getpixel((AVATAR_SIZE[0] // 2, AVATAR_SIZE[1] // 2))[3] == 255
    return image


def mirrored_blurred_vertical_extension(source: Image.Image) -> Image.Image:
    target_width, target_height = BACKGROUND_SIZE
    image = source.convert("RGB")
    scaled_height = round(image.height * target_width / image.width)
    image = image.resize((target_width, scaled_height), Image.Resampling.LANCZOS)

    if image.height >= target_height:
        top = (image.height - target_height) // 2
        result = image.crop((0, top, target_width, top + target_height))
        assert result.size == BACKGROUND_SIZE
        return result

    missing = target_height - image.height
    pad_top = missing // 2
    pad_bottom = missing - pad_top
    if pad_top > image.height or pad_bottom > image.height:
        raise ValueError("Source is too short for one-pass mirrored edge extension")

    extended = Image.new("RGB", BACKGROUND_SIZE)
    top_strip = image.crop((0, 0, target_width, pad_top)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    bottom_strip = image.crop(
        (0, image.height - pad_bottom, target_width, image.height)
    ).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    extended.paste(top_strip, (0, 0))
    extended.paste(image, (0, pad_top))
    extended.paste(bottom_strip, (0, pad_top + image.height))

    blurred = extended.filter(ImageFilter.GaussianBlur(BACKGROUND_EDGE_BLUR))
    blend_mask = Image.new("L", BACKGROUND_SIZE, 0)
    draw = ImageDraw.Draw(blend_mask)
    top_start = max(0, pad_top - BACKGROUND_BLEND_BAND)
    top_end = min(target_height, pad_top + BACKGROUND_BLEND_BAND)
    bottom_seam = pad_top + image.height
    bottom_start = max(0, bottom_seam - BACKGROUND_BLEND_BAND)
    bottom_end = min(target_height, bottom_seam + BACKGROUND_BLEND_BAND)

    draw.rectangle((0, 0, target_width, top_start), fill=255)
    for y in range(top_start, top_end):
        alpha = round(255 * (top_end - y) / max(1, top_end - top_start))
        draw.line((0, y, target_width, y), fill=alpha)
    for y in range(bottom_start, bottom_end):
        alpha = round(255 * (y - bottom_start) / max(1, bottom_end - bottom_start))
        draw.line((0, y, target_width, y), fill=alpha)
    draw.rectangle((0, bottom_end, target_width, target_height), fill=255)

    result = Image.composite(blurred, extended, blend_mask)

    # Mirroring can move a rail, lamp, or curtain from near the source edge to
    # the new outer edge.  Preserve the requested mirror+blur extension while
    # smoothly grounding its outer portion in pure black.  Alpha reaches zero
    # at the original-image seam, so the central source remains untouched.
    darken_mask = Image.new("L", BACKGROUND_SIZE, 0)
    darken_draw = ImageDraw.Draw(darken_mask)
    top_solid = round(pad_top * BACKGROUND_SOLID_BLACK_FRACTION)
    bottom_solid = round(pad_bottom * BACKGROUND_SOLID_BLACK_FRACTION)
    darken_draw.rectangle((0, 0, target_width, top_solid), fill=255)
    for y in range(top_solid, pad_top):
        t = (pad_top - y) / max(1, pad_top - top_solid)
        alpha = round(255 * t * t * (3.0 - 2.0 * t))
        darken_draw.line((0, y, target_width, y), fill=alpha)
    bottom_seam_y = pad_top + image.height
    for y in range(bottom_seam_y, target_height - bottom_solid):
        t = (y - bottom_seam_y) / max(1, target_height - bottom_solid - bottom_seam_y)
        alpha = round(255 * t * t * (3.0 - 2.0 * t))
        darken_draw.line((0, y, target_width, y), fill=alpha)
    darken_draw.rectangle(
        (0, target_height - bottom_solid, target_width, target_height), fill=255
    )
    result = Image.composite(Image.new("RGB", BACKGROUND_SIZE, (0, 0, 0)), result, darken_mask)
    assert result.size == BACKGROUND_SIZE
    return result


def postprocess_table_thumb(source: Image.Image) -> Image.Image:
    image = source.convert("RGB")
    desired_ratio = TABLE_THUMB_SIZE[0] / TABLE_THUMB_SIZE[1]
    source_ratio = image.width / image.height
    if source_ratio < desired_ratio:
        crop_height = round(image.width / desired_ratio)
        top = (image.height - crop_height) // 2
        image = image.crop((0, top, image.width, top + crop_height))
    elif source_ratio > desired_ratio:
        crop_width = round(image.height * desired_ratio)
        left = (image.width - crop_width) // 2
        image = image.crop((left, 0, left + crop_width, image.height))
    result = image.resize(TABLE_THUMB_SIZE, Image.Resampling.LANCZOS)
    assert result.size == TABLE_THUMB_SIZE
    return result


def postprocess(source: Image.Image, spec: AssetSpec) -> Image.Image:
    if spec.group == "avatars":
        return postprocess_avatar(source)
    if spec.group == "backgrounds":
        return mirrored_blurred_vertical_extension(source)
    return postprocess_table_thumb(source)


# ---------------------------------------------------------------------------
# Contact sheets, previews, manifest, validation
# ---------------------------------------------------------------------------

def build_avatar_contact() -> Path | None:
    paths = [OUTPUT_DIR / spec.filename for spec in AVATAR_SPECS]
    if not all(path.exists() for path in paths):
        return None
    sheet = Image.new("RGB", PREVIEW_SPECS["contact_avatars.png"][0], PAGE_BG)
    for index, path in enumerate(paths):
        with Image.open(path) as source:
            avatar = source.convert("RGBA").resize(
                (AVATAR_CONTACT_THUMB, AVATAR_CONTACT_THUMB), Image.Resampling.LANCZOS
            )
        sheet.paste(avatar, (index * AVATAR_CONTACT_THUMB, 0), avatar)
    path = OUTPUT_DIR / "contact_avatars.png"
    save_png(sheet, path)
    return path


def build_background_previews() -> list[Path]:
    output: list[Path] = []
    for spec in BACKGROUND_SPECS:
        source_path = OUTPUT_DIR / spec.filename
        if not source_path.exists():
            continue
        with Image.open(source_path) as source:
            preview = source.convert("RGB").resize(BACKGROUND_PREVIEW_SIZE, Image.Resampling.LANCZOS)
        path = OUTPUT_DIR / f"preview_{spec.filename}"
        save_png(preview, path)
        output.append(path)
    return output


def build_table_thumb_contact() -> Path | None:
    paths = [OUTPUT_DIR / spec.filename for spec in TABLE_THUMB_SPECS]
    if not all(path.exists() for path in paths):
        return None
    width, height = TABLE_THUMB_CONTACT_SIZE
    sheet = Image.new("RGB", PREVIEW_SPECS["contact_table_thumbs.png"][0], PAGE_BG)
    for index, path in enumerate(paths):
        with Image.open(path) as source:
            thumb = source.convert("RGB").resize((width, height), Image.Resampling.LANCZOS)
        sheet.paste(thumb, (index * width, 0))
    path = OUTPUT_DIR / "contact_table_thumbs.png"
    save_png(sheet, path)
    return path


def build_derivatives() -> list[Path]:
    output: list[Path] = []
    avatar_contact = build_avatar_contact()
    if avatar_contact:
        output.append(avatar_contact)
    output.extend(build_background_previews())
    thumb_contact = build_table_thumb_contact()
    if thumb_contact:
        output.append(thumb_contact)
    return output


def write_manifest(model: str, quality: str,
                   generation_route: str = "openai_images_api") -> None:
    files = []
    for spec in ALL_SPECS:
        path = OUTPUT_DIR / spec.filename
        files.append({
            "file": spec.filename,
            "key": spec.key,
            "group": spec.group,
            "purpose": spec.purpose,
            "size": list(spec.final_size),
            "api_source_size": spec.api_size,
            "model": model,
            "quality": quality,
            "prompt": full_prompt(spec),
            "generated": path.exists(),
        })
    previews = [
        {
            "file": filename,
            "purpose": purpose,
            "size": list(size),
            "derived": True,
            "generated": (OUTPUT_DIR / filename).exists(),
        }
        for filename, (size, purpose) in PREVIEW_SPECS.items()
    ]
    manifest = {
        "generator": "tools/gen_art_assets.py",
        "generation_route": generation_route,
        "global_style": STYLE_SUFFIX,
        "files": files,
        "previews": previews,
    }
    MANIFEST_PATH.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def validate_image(path: Path, expected_size: tuple[int, int],
                   expected_mode: str | None = None) -> None:
    with Image.open(path) as image:
        image.load()
        if image.format != "PNG":
            raise AssertionError(f"{path.name}: expected PNG, got {image.format}")
        if image.size != expected_size:
            raise AssertionError(
                f"{path.name}: expected {expected_size[0]}x{expected_size[1]}, "
                f"got {image.width}x{image.height}"
            )
        if expected_mode and image.mode != expected_mode:
            raise AssertionError(f"{path.name}: expected {expected_mode}, got {image.mode}")
        if "icc_profile" not in image.info:
            raise AssertionError(f"{path.name}: missing embedded sRGB profile")


def validate_outputs(specs: tuple[AssetSpec, ...], require_previews: bool) -> None:
    for spec in specs:
        path = OUTPUT_DIR / spec.filename
        if not path.exists():
            raise AssertionError(f"Missing required output: {path}")
        validate_image(path, spec.final_size, "RGBA" if spec.group == "avatars" else "RGB")
        if spec.group == "avatars":
            with Image.open(path) as avatar:
                alpha = avatar.getchannel("A")
                if alpha.getpixel((0, 0)) != 0 or alpha.getpixel((256, 256)) != 255:
                    raise AssertionError(f"{path.name}: invalid circular alpha mask")

    for filename, (size, _) in PREVIEW_SPECS.items():
        path = OUTPUT_DIR / filename
        if path.exists():
            validate_image(path, size, "RGB")
        elif require_previews:
            raise AssertionError(f"Missing required preview: {path}")

    if MANIFEST_PATH.exists():
        manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        if len(manifest.get("files", [])) != len(ALL_SPECS):
            raise AssertionError("manifest.json does not describe all primary assets")
    elif require_previews:
        raise AssertionError(f"Missing required manifest: {MANIFEST_PATH}")


# ---------------------------------------------------------------------------
# Command-line workflow
# ---------------------------------------------------------------------------

def selected_specs(selectors: list[str] | None) -> tuple[AssetSpec, ...]:
    if not selectors:
        return ALL_SPECS
    selected: list[AssetSpec] = []
    valid_groups = {spec.group for spec in ALL_SPECS}
    for selector in selectors:
        if selector in valid_groups:
            selected.extend(spec for spec in ALL_SPECS if spec.group == selector)
        elif selector in SPEC_BY_KEY:
            selected.append(SPEC_BY_KEY[selector])
        else:
            choices = ", ".join(sorted(valid_groups | set(SPEC_BY_KEY)))
            raise ValueError(f"Unknown --only value {selector!r}. Choices: {choices}")
    # Stable de-duplication if a group and one of its members are both named.
    return tuple(dict.fromkeys(selected))


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--only", action="append", metavar="KEY_OR_GROUP",
        help="Generate one key or group; may be repeated (avatars/backgrounds/table_thumbs).",
    )
    parser.add_argument("--force", action="store_true", help="Regenerate and overwrite existing assets.")
    parser.add_argument("--dry-run", action="store_true", help="Print jobs without API calls or writes.")
    parser.add_argument(
        "--validate-only", action="store_true",
        help="Validate existing outputs; with no --only, require the complete set.",
    )
    parser.add_argument("--model", default=DEFAULT_MODEL, help="OpenAI image model name.")
    parser.add_argument(
        "--quality", default=DEFAULT_QUALITY, choices=("low", "medium", "high", "auto")
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        specs = selected_specs(args.only)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    if args.dry_run:
        print(f"model={args.model} quality={args.quality} output={OUTPUT_DIR}")
        for spec in specs:
            print(f"{spec.key}: API {spec.api_size} -> {spec.final_size[0]}x{spec.final_size[1]}")
            print(f"  {full_prompt(spec)}")
        return 0

    if args.validate_only:
        try:
            validate_outputs(specs, require_previews=not args.only)
        except (AssertionError, OSError, json.JSONDecodeError) as exc:
            print(f"validation error: {exc}", file=sys.stderr)
            return 1
        print(f"Validated {len(specs)} selected primary asset specifications")
        return 0

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    # Keep a useful prompt manifest even if credentials are absent or an API
    # batch stops partway through.  The per-file generated flag reflects disk.
    build_derivatives()
    write_manifest(args.model, args.quality)
    jobs = [spec for spec in specs if args.force or not (OUTPUT_DIR / spec.filename).exists()]
    if jobs:
        try:
            client = openai_client()
        except RuntimeError as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 2
        for index, spec in enumerate(jobs, start=1):
            print(f"[{index}/{len(jobs)}] Generating {spec.key} at {spec.api_size}...")
            source = generate_source(client, spec, args.model, args.quality)
            result = postprocess(source, spec)
            path = OUTPUT_DIR / spec.filename
            save_png(result, path)
            validate_image(path, spec.final_size, "RGBA" if spec.group == "avatars" else "RGB")
            # This also creates each group's contact sheet as soon as that group
            # becomes complete, even if a later API job fails.
            build_derivatives()
            write_manifest(args.model, args.quality)
            print(f"  wrote {path}")
    else:
        print("All selected primary assets already exist; rebuilding previews and manifest.")

    build_derivatives()
    write_manifest(args.model, args.quality)
    require_previews = not args.only and len(specs) == len(ALL_SPECS)
    validate_outputs(specs, require_previews=require_previews)
    print(f"Generation/post-processing complete. Manifest: {MANIFEST_PATH}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
