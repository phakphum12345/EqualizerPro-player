#!/usr/bin/env python3
"""Generate consistent launcher assets from the checked-in SVG brand master.

Requires cairosvg (installed by the icon-generation CI step).
"""
from __future__ import annotations

import json
import re
from pathlib import Path

import cairosvg

ROOT = Path(__file__).resolve().parents[1]
MASTER = ROOT / "assets/branding/equalizerpro-app-icon-master.svg"
IOS_CONTENTS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json"

ANDROID_DENSITIES = {
    "mdpi": (48, 108),
    "hdpi": (72, 162),
    "xhdpi": (96, 216),
    "xxhdpi": (144, 324),
    "xxxhdpi": (192, 432),
}


def render(svg: bytes, size: int, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(
        bytestring=svg,
        write_to=str(destination),
        output_width=size,
        output_height=size,
    )


def main() -> None:
    master = MASTER.read_bytes()
    source = master.decode("utf-8")
    background = re.search(
        r'\s*<rect width="1024" height="1024" fill="url\(#bg\)"/>',
        source,
    )
    if background is None:
        raise SystemExit("Master SVG must contain the full-bleed background rect.")
    foreground_source = source[:background.start()] + source[background.end():]
    foreground = foreground_source.encode("utf-8")

    # Source-of-truth brand preview.
    render(master, 1024, ROOT / "assets/branding/app_icon.png")

    # Legacy Android launcher icons and transparent adaptive foregrounds.
    for density, (legacy_size, foreground_size) in ANDROID_DENSITIES.items():
        folder = ROOT / "android/app/src/main/res" / f"mipmap-{density}"
        render(master, legacy_size, folder / "ic_launcher.png")
        render(foreground, foreground_size, folder / "ic_launcher_foreground.png")

    # Preserve the existing Xcode asset-catalog filenames and metadata.
    catalog = json.loads(IOS_CONTENTS.read_text(encoding="utf-8"))
    for item in catalog.get("images", []):
        filename = item.get("filename")
        size = item.get("size")
        scale = item.get("scale")
        if not filename or not size or not scale:
            continue
        logical_size = float(size.split("x", 1)[0])
        pixel_scale = int(scale.rstrip("x"))
        pixels = round(logical_size * pixel_scale)
        render(master, pixels, IOS_CONTENTS.parent / filename)

    # Keep web/PWA launch assets in sync with the same master artwork.
    render(master, 64, ROOT / "web/favicon.png")
    render(master, 192, ROOT / "web/icons/Icon-192.png")
    render(master, 512, ROOT / "web/icons/Icon-512.png")
    render(master, 192, ROOT / "web/icons/Icon-maskable-192.png")
    render(master, 512, ROOT / "web/icons/Icon-maskable-512.png")


if __name__ == "__main__":
    main()
