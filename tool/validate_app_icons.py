#!/usr/bin/env python3
"""Validate committed launcher assets and platform-specific dimensions."""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ANDROID_DENSITIES = {
    "mdpi": (48, 108),
    "hdpi": (72, 162),
    "xhdpi": (96, 216),
    "xxhdpi": (144, 324),
    "xxxhdpi": (192, 432),
}
WEB_ASSETS = {
    "web/favicon.png": 64,
    "web/icons/Icon-192.png": 192,
    "web/icons/Icon-512.png": 512,
    "web/icons/Icon-maskable-192.png": 192,
    "web/icons/Icon-maskable-512.png": 512,
}


def verify_png(relative_path: str, expected_size: int, *, transparent: bool = False) -> None:
    path = ROOT / relative_path
    if not path.is_file():
        raise SystemExit(f"Missing launcher asset: {relative_path}")
    with Image.open(path) as image:
        if image.format != "PNG":
            raise SystemExit(f"{relative_path} is not PNG")
        if image.size != (expected_size, expected_size):
            raise SystemExit(
                f"{relative_path} is {image.size}, expected {expected_size}x{expected_size}"
            )
        if transparent and image.convert("RGBA").getpixel((0, 0))[3] != 0:
            raise SystemExit(f"{relative_path} must have a transparent corner")


def main() -> None:
    verify_png("assets/branding/app_icon.png", 1024)

    for density, (legacy_size, foreground_size) in ANDROID_DENSITIES.items():
        folder = f"android/app/src/main/res/mipmap-{density}"
        verify_png(f"{folder}/ic_launcher.png", legacy_size)
        verify_png(
            f"{folder}/ic_launcher_foreground.png",
            foreground_size,
            transparent=True,
        )

    contents_path = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json"
    catalog = json.loads(contents_path.read_text(encoding="utf-8"))
    for item in catalog.get("images", []):
        filename = item.get("filename")
        size = item.get("size")
        scale = item.get("scale")
        if not filename or not size or not scale:
            continue
        pixels = round(float(size.split("x", 1)[0]) * int(scale.rstrip("x")))
        verify_png(
            f"ios/Runner/Assets.xcassets/AppIcon.appiconset/{filename}",
            pixels,
        )

    for relative_path, pixels in WEB_ASSETS.items():
        verify_png(relative_path, pixels)

    adaptive = (
        ROOT / "android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml"
    ).read_text(encoding="utf-8")
    manifest = (
        ROOT / "android/app/src/main/AndroidManifest.xml"
    ).read_text(encoding="utf-8")
    if "@mipmap/ic_launcher_foreground" not in adaptive:
        raise SystemExit("Adaptive icon must reference the generated foreground.")
    if "@color/ic_launcher_background" not in adaptive:
        raise SystemExit("Adaptive icon must reference the launcher background color.")
    if 'android:icon="@mipmap/ic_launcher"' not in manifest:
        raise SystemExit("Android manifest must reference the generated launcher icon.")
    if 'android:roundIcon="@mipmap/ic_launcher"' not in manifest:
        raise SystemExit("Android manifest roundIcon must use the adaptive launcher resource.")

    print("Android, iOS and Web launcher assets are present and dimensionally valid.")


if __name__ == "__main__":
    main()
