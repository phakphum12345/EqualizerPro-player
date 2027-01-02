#!/usr/bin/env python3
"""Generate Android, iOS and Web launcher assets from the SVG brand master.

Requires Inkscape and Pillow. Inkscape renders SVG filters/glow faithfully;
Pillow creates the platform-specific raster sizes from the 1024px masters.
"""
from __future__ import annotations

import json
import re
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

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


def render_master(svg: bytes, output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".svg") as source:
        source.write(svg)
        source.flush()
        subprocess.run(
            [
                "inkscape",
                source.name,
                f"--export-filename={output}",
                "--export-width=1024",
                "--export-height=1024",
            ],
            check=True,
            cwd=ROOT,
        )


def save_size(master_png: Path, size: int, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(master_png) as image:
        resized = image.convert("RGBA").resize(
            (size, size),
            Image.Resampling.LANCZOS,
        )
        resized.save(destination, format="PNG", optimize=True)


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
    defs_end = foreground_source.index("</defs>") + len("</defs>")
    foreground_source = (
        foreground_source[:defs_end]
        + '\\n  <g transform="translate(102.4 102.4) scale(0.8)">\\n'
        + foreground_source[defs_end:]
        + '\\n  </g>\\n'
    )
    foreground_svg = foreground_source.encode()

    with tempfile.TemporaryDirectory() as temporary:
        temp = Path(temporary)
        master_png = temp / "master.png"
        foreground_png = temp / "foreground.png"
        render_master(master, master_png)
        render_master(foreground_svg, foreground_png)

        # Source-of-truth brand preview.
        save_size(master_png, 1024, ROOT / "assets/branding/app_icon.png")

        # Legacy Android icons plus transparent adaptive foregrounds.
        for density, (legacy_size, foreground_size) in ANDROID_DENSITIES.items():
            folder = ROOT / "android/app/src/main/res" / f"mipmap-{density}"
            save_size(master_png, legacy_size, folder / "ic_launcher.png")
            save_size(master_png, legacy_size, folder / "ic_launcher_round.png")
            save_size(
                foreground_png,
                foreground_size,
                folder / "ic_launcher_foreground.png",
            )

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
            save_size(master_png, pixels, IOS_CONTENTS.parent / filename)

        # Keep web/PWA launch assets in sync with the same master artwork.
        save_size(master_png, 64, ROOT / "web/favicon.png")
        save_size(master_png, 192, ROOT / "web/icons/Icon-192.png")
        save_size(master_png, 512, ROOT / "web/icons/Icon-512.png")
        save_size(master_png, 192, ROOT / "web/icons/Icon-maskable-192.png")
        save_size(master_png, 512, ROOT / "web/icons/Icon-maskable-512.png")


if __name__ == "__main__":
    main()
