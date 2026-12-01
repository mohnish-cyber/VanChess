#!/usr/bin/env python3
"""Procedurally generate seamless PBR textures and equirectangular environment maps for VanChess."""

from __future__ import annotations

import pathlib
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
TEX_DIR = REPO_ROOT / "VanChess" / "Resources" / "Textures"


def tileable_value_noise(size: int, grid: int, rng: np.random.Generator) -> np.ndarray:
    """Generate a strictly periodic (seamlessly tileable) 2D smooth value noise in [0, 1]."""
    base = rng.random((grid, grid), dtype=np.float32)
    coords = np.linspace(0.0, float(grid), size, endpoint=False, dtype=np.float32)
    i0 = np.floor(coords).astype(np.int32) % grid
    i1 = (i0 + 1) % grid
    f = coords - np.floor(coords)
    # Quintic smoothstep for C2 continuity
    u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0)

    c00 = base[np.ix_(i0, i0)]
    c10 = base[np.ix_(i1, i0)]
    c01 = base[np.ix_(i0, i1)]
    c11 = base[np.ix_(i1, i1)]

    uy = u[:, None]
    ux = u[None, :]
    nx0 = c00 * (1.0 - uy) + c10 * uy
    nx1 = c01 * (1.0 - uy) + c11 * uy
    return (nx0 * (1.0 - ux) + nx1 * ux).astype(np.float32)


def tileable_fbm(
    size: int,
    octaves: list[tuple[int, float]],
    rng: np.random.Generator,
) -> np.ndarray:
    """Multi-octave strictly tileable fBm normalized to [0, 1]."""
    acc = np.zeros((size, size), dtype=np.float32)
    weight_sum = 0.0
    for grid, weight in octaves:
        acc += tileable_value_noise(size, grid, rng) * weight
        weight_sum += weight
    acc /= max(weight_sum, 1e-6)
    lo, hi = float(acc.min()), float(acc.max())
    if hi > lo + 1e-6:
        acc = (acc - lo) / (hi - lo)
    return acc


def tileable_anisotropic_fbm(
    size: int,
    octaves: list[tuple[int, int, float]],
    rng: np.random.Generator,
) -> np.ndarray:
    """Strictly periodic anisotropic value noise (different freq along y and x)."""
    acc = np.zeros((size, size), dtype=np.float32)
    weight_sum = 0.0
    for gy, gx, weight in octaves:
        base = rng.random((gy, gx), dtype=np.float32)
        cy = np.linspace(0.0, float(gy), size, endpoint=False, dtype=np.float32)
        cx = np.linspace(0.0, float(gx), size, endpoint=False, dtype=np.float32)
        iy0 = np.floor(cy).astype(np.int32) % gy
        iy1 = (iy0 + 1) % gy
        ix0 = np.floor(cx).astype(np.int32) % gx
        ix1 = (ix0 + 1) % gx
        fy = cy - np.floor(cy)
        fx = cx - np.floor(cx)
        uy = (fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0))[:, None]
        ux = (fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0))[None, :]
        c00 = base[np.ix_(iy0, ix0)]
        c10 = base[np.ix_(iy1, ix0)]
        c01 = base[np.ix_(iy0, ix1)]
        c11 = base[np.ix_(iy1, ix1)]
        n0 = c00 * (1.0 - uy) + c10 * uy
        n1 = c01 * (1.0 - uy) + c11 * uy
        acc += (n0 * (1.0 - ux) + n1 * ux) * weight
        weight_sum += weight
    acc /= max(weight_sum, 1e-6)
    lo, hi = float(acc.min()), float(acc.max())
    if hi > lo + 1e-6:
        acc = (acc - lo) / (hi - lo)
    return acc


def height_to_normal(height: np.ndarray, strength: float = 2.2) -> np.ndarray:
    """Convert a periodic heightmap [0,1] into an RGB tangent-space normal map uint8."""
    # Periodic central differences via np.roll
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nz = np.ones_like(height, dtype=np.float32)
    nx = -dx
    ny = -dy
    norm = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-8
    nx /= norm
    ny /= norm
    nz /= norm
    rgb = np.stack([(nx * 0.5 + 0.5), (ny * 0.5 + 0.5), (nz * 0.5 + 0.5)], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def lerp_color(t: np.ndarray, c0: tuple[int, int, int], c1: tuple[int, int, int]) -> np.ndarray:
    t3 = np.clip(t, 0.0, 1.0)[..., None]
    a = np.array(c0, dtype=np.float32)
    b = np.array(c1, dtype=np.float32)
    return a * (1.0 - t3) + b * t3


def make_wood(
    size: int,
    seed: int,
    c_base: tuple[int, int, int],
    c_mid: tuple[int, int, int],
    c_dark: tuple[int, int, int],
    ring_freq: float = 7.0,
    warp_amp: float = 0.55,
) -> tuple[np.ndarray, np.ndarray]:
    """Generate seamless wood albedo (uint8 RGB) and height field [0, 1]."""
    rng = np.random.default_rng(seed)
    y = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[None, :]

    warp = tileable_anisotropic_fbm(
        size, [(4, 2, 0.55), (8, 4, 0.30), (16, 8, 0.15)], rng
    )
    fine_grain = tileable_anisotropic_fbm(
        size, [(64, 6, 0.45), (128, 12, 0.35), (256, 24, 0.20)], rng
    )
    pores = tileable_anisotropic_fbm(size, [(128, 16, 0.5), (256, 32, 0.5)], rng)

    # Periodic rings along y (grain runs horizontally along x)
    phase = 2.0 * np.pi * (y * ring_freq + warp * warp_amp)
    rings = 0.5 + 0.5 * np.sin(phase)
    # Sharpen ring transitions slightly for realistic annual rings
    rings = np.power(rings, 0.72)

    tone = 0.68 * rings + 0.24 * fine_grain + 0.08 * warp
    # Blend 3-stop palette
    low_part = lerp_color(np.clip(tone * 2.0, 0.0, 1.0), c_dark, c_mid)
    high_part = lerp_color(np.clip((tone - 0.5) * 2.0, 0.0, 1.0), c_mid, c_base)
    mask = (tone >= 0.5)[..., None]
    rgb = np.where(mask, high_part, low_part)

    # Subtle dark pore streaks
    pore_dip = np.clip((0.28 - pores) / 0.28, 0.0, 1.0)
    rgb *= (1.0 - 0.14 * pore_dip[..., None])

    height = np.clip(0.55 * fine_grain + 0.30 * rings - 0.25 * pore_dip + 0.20, 0.0, 1.0)
    return np.clip(rgb, 0, 255).astype(np.uint8), height.astype(np.float32)


def make_marble(
    size: int,
    seed: int,
    c_base: tuple[int, int, int],
    c_cloud: tuple[int, int, int],
    c_vein: tuple[int, int, int],
    c_accent: tuple[int, int, int] | None = None,
    vein_freq: float = 3.0,
) -> tuple[np.ndarray, np.ndarray]:
    """Generate seamless domain-warped marble albedo and height field."""
    rng = np.random.default_rng(seed)
    y = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[None, :]

    n1 = tileable_fbm(size, [(4, 0.50), (8, 0.25), (16, 0.15), (32, 0.07), (64, 0.03)], rng)
    n2 = tileable_fbm(size, [(4, 0.45), (8, 0.25), (16, 0.15), (32, 0.10), (64, 0.05)], rng)
    micro = tileable_fbm(size, [(16, 0.4), (32, 0.35), (64, 0.25)], rng)

    # Periodic diagonal domain-warped veining
    coord = (x + y) * vein_freq + 2.2 * (n1 - 0.5) + 0.9 * (n2 - 0.5)
    primary_vein = np.abs(np.sin(np.pi * coord))
    primary_vein = np.power(1.0 - primary_vein, 7.5)

    coord2 = (x * 2.0 - y) * (vein_freq * 0.5) + 2.6 * (n2 - 0.5)
    secondary_vein = np.power(1.0 - np.abs(np.sin(np.pi * coord2)), 11.0)

    rgb = lerp_color(0.65 * n1 + 0.35 * micro, c_base, c_cloud)
    rgb = rgb * (1.0 - 0.72 * primary_vein[..., None]) + np.array(c_vein, np.float32) * (
        0.72 * primary_vein[..., None]
    )
    if c_accent is not None:
        rgb = rgb * (1.0 - 0.55 * secondary_vein[..., None]) + np.array(c_accent, np.float32) * (
            0.55 * secondary_vein[..., None]
        )
    else:
        rgb = rgb * (1.0 - 0.38 * secondary_vein[..., None]) + np.array(c_vein, np.float32) * (
            0.38 * secondary_vein[..., None]
        )

    height = np.clip(0.70 + 0.15 * micro - 0.30 * primary_vein - 0.18 * secondary_vein, 0.0, 1.0)
    return np.clip(rgb, 0, 255).astype(np.uint8), height.astype(np.float32)


def make_stone(
    size: int,
    seed: int,
    c_dark: tuple[int, int, int],
    c_mid: tuple[int, int, int],
    c_light: tuple[int, int, int],
) -> tuple[np.ndarray, np.ndarray]:
    """Generate seamless carved stone albedo and bumpy height field."""
    rng = np.random.default_rng(seed)
    broad = tileable_fbm(size, [(4, 0.45), (8, 0.30), (16, 0.15), (32, 0.10)], rng)
    grain = tileable_fbm(size, [(32, 0.40), (64, 0.35), (128, 0.25)], rng)
    speckle = tileable_fbm(size, [(64, 0.5), (128, 0.5)], rng)
    pits = np.clip((0.24 - tileable_fbm(size, [(16, 0.5), (32, 0.5)], rng)) / 0.24, 0.0, 1.0)

    t = np.clip(0.55 * broad + 0.32 * grain + 0.13 * speckle, 0.0, 1.0)
    low_part = lerp_color(np.clip(t * 2.0, 0.0, 1.0), c_dark, c_mid)
    high_part = lerp_color(np.clip((t - 0.5) * 2.0, 0.0, 1.0), c_mid, c_light)
    rgb = np.where((t >= 0.5)[..., None], high_part, low_part)
    rgb *= (1.0 - 0.22 * pits[..., None])

    height = np.clip(0.45 * broad + 0.35 * grain + 0.20 * speckle - 0.35 * pits, 0.0, 1.0)
    return np.clip(rgb, 0, 255).astype(np.uint8), height.astype(np.float32)


def make_obsidian(size: int, seed: int) -> np.ndarray:
    """Generate seamless volcanic obsidian with subtle dark iridescent glass swirls."""
    rng = np.random.default_rng(seed)
    y = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[None, :]
    swirl = tileable_fbm(size, [(4, 0.45), (8, 0.30), (16, 0.15), (32, 0.10)], rng)
    micro = tileable_fbm(size, [(32, 0.5), (64, 0.5)], rng)
    band = 0.5 + 0.5 * np.sin(2.0 * np.pi * (x * 2.0 + y + 1.4 * swirl))
    band = np.power(band, 3.0)

    base = lerp_color(swirl, (12, 14, 20), (26, 30, 42))
    sheen = np.array((52, 62, 86), dtype=np.float32) * (0.35 * band[..., None])
    speck = (micro[..., None] - 0.5) * 8.0
    return np.clip(base + sheen + speck, 0, 255).astype(np.uint8)


def make_brushed_metal(
    size: int,
    seed: int,
    c_dark: tuple[int, int, int],
    c_mid: tuple[int, int, int],
    c_bright: tuple[int, int, int],
) -> tuple[np.ndarray, np.ndarray]:
    """Generate seamless horizontally brushed metal albedo and micro-groove height field."""
    rng = np.random.default_rng(seed)
    # Fine horizontal brush streaks: high vertical freq, low horizontal freq
    streaks = tileable_anisotropic_fbm(
        size, [(128, 4, 0.45), (256, 8, 0.35), (64, 2, 0.20)], rng
    )
    sheen = tileable_fbm(size, [(2, 0.55), (4, 0.30), (8, 0.15)], rng)
    t = np.clip(0.65 * streaks + 0.35 * sheen, 0.0, 1.0)
    low_part = lerp_color(np.clip(t * 2.0, 0.0, 1.0), c_dark, c_mid)
    high_part = lerp_color(np.clip((t - 0.5) * 2.0, 0.0, 1.0), c_mid, c_bright)
    rgb = np.where((t >= 0.5)[..., None], high_part, low_part)
    height = np.clip(0.75 * streaks + 0.25 * sheen, 0.0, 1.0)
    return np.clip(rgb, 0, 255).astype(np.uint8), height.astype(np.float32)


def make_glass_noise(size: int, seed: int) -> np.ndarray:
    """Generate seamless subtle crystal/glass micro-variation map."""
    rng = np.random.default_rng(seed)
    n1 = tileable_fbm(size, [(4, 0.35), (8, 0.25), (16, 0.20), (32, 0.12), (64, 0.08)], rng)
    n2 = tileable_fbm(size, [(16, 0.4), (32, 0.35), (64, 0.25)], rng)
    caustic = np.power(0.5 + 0.5 * np.sin(2.0 * np.pi * (n1 * 2.0 + n2 * 0.7)), 2.2)
    rgb = lerp_color(0.55 * n1 + 0.45 * caustic, (186, 206, 224), (236, 246, 255))
    return np.clip(rgb, 0, 255).astype(np.uint8)


def make_env_studio(width: int = 1024, height: int = 512) -> np.ndarray:
    """Generate a smooth equirectangular studio lighting environment map."""
    v = np.linspace(0.0, 1.0, height, dtype=np.float32)[:, None]  # 0=zenith, 1=nadir
    u = np.linspace(0.0, 1.0, width, endpoint=False, dtype=np.float32)[None, :]
    theta = v * np.pi  # polar angle 0..pi
    phi = u * 2.0 * np.pi  # azimuth 0..2pi

    # Base studio dome: cool neutral top, warm horizon, grounded dark floor
    horizon = np.exp(-np.square((v - 0.5) / 0.16))
    sky = np.clip(1.0 - v * 1.4, 0.0, 1.0)
    floor = np.clip((v - 0.52) / 0.48, 0.0, 1.0)

    r = np.broadcast_to(38.0 + 92.0 * sky + 55.0 * horizon - 26.0 * floor, (height, width)).copy()
    g = np.broadcast_to(40.0 + 94.0 * sky + 48.0 * horizon - 27.0 * floor, (height, width)).copy()
    b = np.broadcast_to(46.0 + 102.0 * sky + 36.0 * horizon - 28.0 * floor, (height, width)).copy()

    # Key softbox light (warm studio softbox upper-left)
    def add_panel(phi0: float, th0: float, sp: float, st: float, col: tuple[float, float, float]):
        nonlocal r, g, b
        dphi = np.angle(np.exp(1j * (phi - phi0)))
        dth = theta - th0
        spot = np.exp(-0.5 * ((dphi / sp) ** 2 + (dth / st) ** 2))
        # Softbox flat-ish top via tanh
        spot = np.tanh(spot * 2.2) / np.tanh(2.2)
        r += spot * col[0]
        g += spot * col[1]
        b += spot * col[2]

    # Overhead warm key panel
    add_panel(0.9, 0.62, 0.42, 0.24, (220.0, 206.0, 182.0))
    # Cool fill softbox opposite side
    add_panel(3.8, 0.95, 0.55, 0.28, (150.0, 170.0, 205.0))
    # Subtle golden rim strip near horizon
    add_panel(5.3, 1.25, 0.70, 0.16, (185.0, 148.0, 92.0))
    # Overhead zenith ambient light ring
    zenith = np.exp(-np.square(v / 0.18))
    r += zenith * 70.0
    g += zenith * 72.0
    b += zenith * 78.0

    img = np.stack([r, g, b], axis=-1)
    img = gaussian_filter(img, sigma=(2.0, 2.0, 0.0), mode=("nearest", "wrap", "nearest"))
    return np.clip(img, 0, 255).astype(np.uint8)


def make_env_dark(width: int = 1024, height: int = 512) -> np.ndarray:
    """Generate a dramatic dark luxury equirectangular environment map."""
    v = np.linspace(0.0, 1.0, height, dtype=np.float32)[:, None]
    u = np.linspace(0.0, 1.0, width, endpoint=False, dtype=np.float32)[None, :]
    theta = v * np.pi
    phi = u * 2.0 * np.pi

    horizon = np.exp(-np.square((v - 0.5) / 0.15))
    r = np.broadcast_to(10.0 + 18.0 * horizon, (height, width)).copy()
    g = np.broadcast_to(12.0 + 18.0 * horizon, (height, width)).copy()
    b = np.broadcast_to(18.0 + 24.0 * horizon, (height, width)).copy()

    def add_spot(phi0: float, th0: float, sp: float, st: float, col: tuple[float, float, float]):
        nonlocal r, g, b
        dphi = np.angle(np.exp(1j * (phi - phi0)))
        dth = theta - th0
        spot = np.exp(-0.5 * ((dphi / sp) ** 2 + (dth / st) ** 2))
        r += spot * col[0]
        g += spot * col[1]
        b += spot * col[2]

    # Warm amber gallery key light
    add_spot(1.1, 0.65, 0.28, 0.20, (235.0, 188.0, 118.0))
    # Crisp cool-blue moonlight rim light
    add_spot(4.1, 0.88, 0.35, 0.22, (98.0, 134.0, 198.0))
    # Subtle gold reflection accent
    add_spot(2.6, 1.32, 0.45, 0.12, (145.0, 110.0, 62.0))
    # Overhead faint pin-spot
    add_spot(0.0, 0.18, 1.2, 0.15, (65.0, 68.0, 82.0))

    img = np.stack([r, g, b], axis=-1)
    img = gaussian_filter(img, sigma=(2.0, 2.0, 0.0), mode=("nearest", "wrap", "nearest"))
    return np.clip(img, 0, 255).astype(np.uint8)


def save_hi_lo(name: str, arr_hi: np.ndarray, quality_hi: int = 84, quality_lo: int = 82) -> tuple[int, int]:
    """Save 1024px _hi.jpg and downsampled 512px _lo.jpg, returning byte sizes."""
    img_hi = Image.fromarray(arr_hi)
    if img_hi.mode != "RGB":
        img_hi = img_hi.convert("RGB")
    p_hi = TEX_DIR / f"{name}_hi.jpg"
    img_hi.save(p_hi, format="JPEG", quality=quality_hi, optimize=True, progressive=True)

    img_lo = img_hi.resize((512, 512), Image.Resampling.LANCZOS)
    p_lo = TEX_DIR / f"{name}_lo.jpg"
    img_lo.save(p_lo, format="JPEG", quality=quality_lo, optimize=True, progressive=True)
    return p_hi.stat().st_size, p_lo.stat().st_size


def height_to_rough_rgb(height: np.ndarray, lo: float, hi: float) -> np.ndarray:
    """Map normalized height/variation into a calibrated roughness range [lo, hi]."""
    r = np.clip(lo + (1.0 - height) * (hi - lo), 0.0, 1.0)
    u8 = np.clip(r * 255.0, 0, 255).astype(np.uint8)
    return np.stack([u8, u8, u8], axis=-1)


def main() -> int:
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    size = 1024
    total_bytes = 0
    manifest: list[tuple[str, str, str]] = []

    print("Generating seamless 1024px/512px PBR textures ...")

    # 1. Woods + wood normal/roughness
    wood_light_rgb, wood_h1 = make_wood(
        size, 101, (238, 212, 170), (218, 184, 134), (188, 148, 98), ring_freq=6.0, warp_amp=0.45
    )
    wood_dark_rgb, wood_h2 = make_wood(
        size, 102, (124, 78, 46), (92, 54, 30), (58, 32, 18), ring_freq=7.0, warp_amp=0.55
    )
    walnut_rgb, _ = make_wood(
        size, 103, (96, 60, 34), (66, 39, 22), (38, 21, 12), ring_freq=8.0, warp_amp=0.72
    )
    wood_normal_rgb = height_to_normal(wood_h1, strength=2.6)
    wood_rough_rgb = height_to_rough_rgb(wood_h1, 0.26, 0.48)

    # 2. Marbles + marble normal/roughness
    marble_white_rgb, marble_h = make_marble(
        size, 201, (242, 240, 236), (222, 220, 216), (142, 146, 152), (186, 178, 166), vein_freq=3.0
    )
    marble_black_rgb, _ = make_marble(
        size, 202, (20, 22, 26), (34, 37, 44), (210, 208, 202), (196, 168, 112), vein_freq=3.0
    )
    marble_green_rgb, _ = make_marble(
        size, 203, (22, 62, 46), (36, 90, 66), (178, 212, 192), (228, 236, 228), vein_freq=3.0
    )
    marble_normal_rgb = height_to_normal(marble_h, strength=1.2)
    marble_rough_rgb = height_to_rough_rgb(marble_h, 0.08, 0.24)

    # 3. Stones + stone normal/roughness
    stone_light_rgb, stone_h = make_stone(
        size, 301, (158, 150, 138), (192, 184, 172), (222, 215, 204)
    )
    stone_dark_rgb, _ = make_stone(
        size, 302, (46, 50, 56), (72, 76, 84), (104, 108, 116)
    )
    stone_normal_rgb = height_to_normal(stone_h, strength=4.0)
    stone_rough_rgb = height_to_rough_rgb(stone_h, 0.62, 0.88)

    # 4. Obsidian
    obsidian_rgb = make_obsidian(size, 401)

    # 5. Metals + metal normal/roughness
    gold_rgb, metal_h = make_brushed_metal(
        size, 501, (162, 120, 38), (214, 172, 68), (246, 216, 124)
    )
    silver_rgb, _ = make_brushed_metal(
        size, 502, (148, 154, 162), (196, 202, 210), (236, 240, 246)
    )
    metal_normal_rgb = height_to_normal(metal_h, strength=1.6)
    metal_rough_rgb = height_to_rough_rgb(metal_h, 0.16, 0.36)

    # 6. Glass noise
    glass_rgb = make_glass_noise(size, 601)

    pbr_entries = [
        ("wood_light", wood_light_rgb, "Albedo — warm maple/birch light wood"),
        ("wood_dark", wood_dark_rgb, "Albedo — rich walnut/rosewood dark wood"),
        ("walnut_frame", walnut_rgb, "Albedo — deep luxury walnut board frame"),
        ("marble_white", marble_white_rgb, "Albedo — Carrara white marble with grey/taupe veins"),
        ("marble_black", marble_black_rgb, "Albedo — Nero Marquina black marble with white/gold veins"),
        ("marble_green", marble_green_rgb, "Albedo — Verde Alpi emerald marble with pale veins"),
        ("stone_light", stone_light_rgb, "Albedo — medieval warm limestone/travertine"),
        ("stone_dark", stone_dark_rgb, "Albedo — carved dark slate/basalt stone"),
        ("obsidian", obsidian_rgb, "Albedo — dark volcanic obsidian glass"),
        ("gold_brushed", gold_rgb, "Albedo — 24k brushed royal gold"),
        ("silver_brushed", silver_rgb, "Albedo — brushed sterling silver/platinum"),
        ("glass_noise", glass_rgb, "Albedo/Refraction — crystal glass micro-variation"),
        ("wood_normal", wood_normal_rgb, "Normal (tangent-space) — wood grain & pores"),
        ("marble_normal", marble_normal_rgb, "Normal (tangent-space) — polished marble micro-veins"),
        ("stone_normal", stone_normal_rgb, "Normal (tangent-space) — chiseled stone surface"),
        ("metal_normal", metal_normal_rgb, "Normal (tangent-space) — brushed metal grooves"),
        ("wood_rough", wood_rough_rgb, "Roughness — satin-finished wood (0.26–0.48)"),
        ("marble_rough", marble_rough_rgb, "Roughness — high-polish marble (0.08–0.24)"),
        ("stone_rough", stone_rough_rgb, "Roughness — matte carved stone (0.62–0.88)"),
        ("metal_rough", metal_rough_rgb, "Roughness — satin brushed metal (0.16–0.36)"),
    ]

    for name, arr, desc in pbr_entries:
        q_hi = 92
        q_lo = 88
        s_hi, s_lo = save_hi_lo(name, arr, quality_hi=q_hi, quality_lo=q_lo)
        total_bytes += s_hi + s_lo
        manifest.append((f"{name}_hi.jpg", "1024x1024", f"{desc} (High)"))
        manifest.append((f"{name}_lo.jpg", "512x512", f"{desc} (Low)"))
        print(f"  {name:16s} hi={s_hi / 1024:6.1f} KB  lo={s_lo / 1024:5.1f} KB")

    # 7. Equirectangular environment maps
    for env_name, env_fn, env_desc in [
        ("env_studio.jpg", make_env_studio, "Equirectangular bright luxury studio softbox lighting"),
        ("env_dark.jpg", make_env_dark, "Equirectangular dark obsidian gallery rim lighting"),
    ]:
        env_arr = env_fn(1024, 512)
        p_env = TEX_DIR / env_name
        Image.fromarray(env_arr).save(p_env, format="JPEG", quality=88, optimize=True, progressive=True)
        sz = p_env.stat().st_size
        total_bytes += sz
        manifest.append((env_name, "1024x512", env_desc))
        print(f"  {env_name:16s} size={sz / 1024:6.1f} KB")

    # Write Textures/README.md
    readme_lines = [
        "# VanChess Procedural PBR Textures",
        "",
        "All textures in this directory are original, procedurally generated seamless PBR maps",
        "produced by `tools/content/generate_textures.py` using strictly periodic (toroidal) noise.",
        "",
        "## Quality Variants",
        "- `*_hi.jpg` — `1024x1024` seamless textures for High / Ultra graphics quality.",
        "- `*_lo.jpg` — `512x512` seamless textures for Low / Medium graphics quality.",
        "- `env_*.jpg` — `1024x512` equirectangular lighting environments for `SCNScene.lightingEnvironment`.",
        "",
        "## File Manifest",
        "",
        "| Filename | Resolution | Description |",
        "|---|---|---|",
    ]
    for fname, res, desc in manifest:
        readme_lines.append(f"| `{fname}` | {res} | {desc} |")
    readme_lines.append("")
    (TEX_DIR / "README.md").write_text("\n".join(readme_lines), encoding="utf-8")

    print(f"Generated {len(manifest)} texture images in {TEX_DIR} (total {total_bytes / (1024 * 1024):.2f} MB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
