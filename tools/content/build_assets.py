#!/usr/bin/env python3
"""Build VanChess/Resources/Assets.xcassets (AppIcon, SplashLogo, SplashBackground, Colorsets)."""

from __future__ import annotations

import json
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation, label

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
ASSETS_DIR = REPO_ROOT / "VanChess" / "Resources" / "Assets.xcassets"

# Default generated source image paths (can be overridden via CLI args)
DEFAULT_BRAIN_DIR = pathlib.Path(
    "/home/antigravity/.gemini/jetski/brain/6285395a042f784343f1c27f1e028f06"
)


def find_latest(directory: pathlib.Path, prefix: str) -> pathlib.Path:
    matches = sorted(directory.glob(f"{prefix}_*.jpg")) + sorted(directory.glob(f"{prefix}_*.png"))
    if not matches:
        raise FileNotFoundError(f"No image matching {prefix}_* in {directory}")
    return matches[-1]


def write_json(path: pathlib.Path, obj: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, indent=2) + "\n", encoding="utf-8")


def build_app_icon(src: pathlib.Path) -> pathlib.Path:
    """Create exact 1024x1024 RGB PNG with NO alpha channel + Xcode 14+ single-size Contents.json."""
    out_dir = ASSETS_DIR / "AppIcon.appiconset"
    out_dir.mkdir(parents=True, exist_ok=True)
    img = Image.open(src).convert("RGB")
    # Center-crop square if needed
    w, h = img.size
    if w != h:
        s = min(w, h)
        left = (w - s) // 2
        top = (h - s) // 2
        img = img.crop((left, top, left + s, top + s))
    if img.size != (1024, 1024):
        img = img.resize((1024, 1024), Image.Resampling.LANCZOS)

    out_png = out_dir / "AppIcon-1024.png"
    img.save(out_png, format="PNG", optimize=True)

    # Verify strict App Store icon requirements: 1024x1024 RGB, NO alpha channel
    check = Image.open(out_png)
    assert check.size == (1024, 1024), f"Expected 1024x1024, got {check.size}"
    assert check.mode == "RGB", f"Expected RGB (no alpha), got {check.mode}"
    assert "transparency" not in check.info, "AppIcon must not have transparency metadata"

    write_json(
        out_dir / "Contents.json",
        {
            "images": [
                {
                    "filename": "AppIcon-1024.png",
                    "idiom": "universal",
                    "platform": "ios",
                    "size": "1024x1024",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )
    print(f"  AppIcon-1024.png: {check.size} {check.mode} ({out_png.stat().st_size / 1024:.1f} KB)")
    return out_png


def build_splash_logo(src: pathlib.Path) -> pathlib.Path:
    """Extract clean golden knight emblem onto transparent RGBA PNG with smooth anti-aliased edges."""
    out_dir = ASSETS_DIR / "SplashLogo.imageset"
    out_dir.mkdir(parents=True, exist_ok=True)

    img = Image.open(src).convert("RGB")
    arr = np.asarray(img, dtype=np.float32)
    max_c = arr.max(axis=-1)

    # Exterior connected component of pure-dark pixels (connected to the image border)
    dark_mask = max_c < 20.0
    labeled, _ = label(dark_mask)
    border_labels = set(
        np.concatenate(
            [labeled[0, :], labeled[-1, :], labeled[:, 0], labeled[:, -1]]
        ).tolist()
    )
    border_labels.discard(0)
    exterior_bg = np.isin(labeled, list(border_labels))

    # Build soft alpha around the exterior boundary only (preserving dark interior bronze shadows)
    near_bg = binary_dilation(exterior_bg, iterations=3)
    alpha = np.ones_like(max_c, dtype=np.float32)
    alpha[exterior_bg] = 0.0
    fringe = near_bg & (~exterior_bg)
    # Smooth anti-aliased ramp on the 3px outer fringe
    fringe_alpha = np.clip((max_c[fringe] - 10.0) / 38.0, 0.0, 1.0)
    alpha[fringe] = fringe_alpha

    # Un-premultiply fringe pixels against black background to prevent dark halo
    rgb = arr.copy()
    safe_a = np.maximum(alpha[fringe], 0.15)[..., None]
    rgb[fringe] = np.clip(rgb[fringe] / safe_a, 0.0, 255.0)
    rgb[alpha <= 0.01] = 0.0

    rgba = np.dstack([rgb, alpha * 255.0]).astype(np.uint8)
    out_img = Image.fromarray(rgba, mode="RGBA")

    # Tight square crop around the knight with comfortable 10% padding
    bbox = out_img.getbbox()
    if bbox:
        x0, y0, x1, y1 = bbox
        bw, bh = x1 - x0, y1 - y0
        side = int(max(bw, bh) * 1.16)
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        crop = out_img.crop(bbox)
        canvas.paste(crop, ((side - bw) // 2, (side - bh) // 2))
        out_img = canvas

    out_img = out_img.resize((768, 768), Image.Resampling.LANCZOS)
    out_png = out_dir / "SplashLogo.png"
    out_img.save(out_png, format="PNG", optimize=True)

    check = Image.open(out_png)
    assert check.mode == "RGBA"
    alpha_arr = np.asarray(check)[:, :, 3]
    transparent_ratio = float(np.mean(alpha_arr == 0))
    assert transparent_ratio > 0.30, f"Expected transparent background, got {transparent_ratio:.2%}"

    write_json(
        out_dir / "Contents.json",
        {
            "images": [
                {
                    "filename": "SplashLogo.png",
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )
    print(
        f"  SplashLogo.png: {check.size} {check.mode} transparent={transparent_ratio:.1%} "
        f"({out_png.stat().st_size / 1024:.1f} KB)"
    )
    return out_png


def build_splash_background(src: pathlib.Path) -> pathlib.Path:
    """Create dark luxury SplashBackground imageset (1600x1200 high-quality JPEG)."""
    out_dir = ASSETS_DIR / "SplashBackground.imageset"
    out_dir.mkdir(parents=True, exist_ok=True)

    img = Image.open(src).convert("RGB")
    img = img.resize((1600, 1200), Image.Resampling.LANCZOS)
    out_jpg = out_dir / "SplashBackground.jpg"
    img.save(out_jpg, format="JPEG", quality=88, optimize=True, progressive=True)

    write_json(
        out_dir / "Contents.json",
        {
            "images": [
                {
                    "filename": "SplashBackground.jpg",
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )
    print(f"  SplashBackground.jpg: {img.size} {img.mode} ({out_jpg.stat().st_size / 1024:.1f} KB)")
    return out_jpg


def rgb_color_entry(hex_color: str, dark: bool = False) -> dict:
    h = hex_color.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    entry: dict = {
        "color": {
            "color-space": "srgb",
            "components": {
                "alpha": "1.000",
                "blue": f"{b:.3f}",
                "green": f"{g:.3f}",
                "red": f"{r:.3f}",
            },
        },
        "idiom": "universal",
    }
    if dark:
        entry["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
    return entry


def build_colorsets() -> None:
    colors = {
        "AccentColor": ("#D4AF37", "#E2BE4C"),
        "VCGold": ("#D4AF37", "#E5C158"),
        "VCBackground": ("#0E1016", "#0A0C10"),
        "VCSurface": ("#181C26", "#141821"),
    }
    for name, (any_hex, dark_hex) in colors.items():
        cdir = ASSETS_DIR / f"{name}.colorset"
        write_json(
            cdir / "Contents.json",
            {
                "colors": [
                    rgb_color_entry(any_hex, dark=False),
                    rgb_color_entry(dark_hex, dark=True),
                ],
                "info": {"author": "xcode", "version": 1},
            },
        )
        print(f"  {name}.colorset: any={any_hex}, dark={dark_hex}")


def main() -> int:
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    write_json(
        ASSETS_DIR / "Contents.json",
        {"info": {"author": "xcode", "version": 1}},
    )

    src_dir = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_BRAIN_DIR
    icon_src = find_latest(src_dir, "vanchess_app_icon")
    logo_src = find_latest(src_dir, "vanchess_splash_logo")
    bg_src = find_latest(src_dir, "vanchess_splash_bg")

    print("Building Assets.xcassets ...")
    build_app_icon(icon_src)
    build_splash_logo(logo_src)
    build_splash_background(bg_src)
    build_colorsets()
    print("Assets.xcassets complete.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
