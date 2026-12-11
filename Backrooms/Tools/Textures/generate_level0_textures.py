#!/usr/bin/env python3
"""Generate the Level 0 PBR texture sets (original designs, no third-party imagery).

All textures are seamless (periodic noise via FFT filtering) and authored for a known
real-world size so that materials can use physically correct tiling:

  Wallpaper     0.53 m x 0.53 m  (one standard roll width, one pattern repeat)
  Ceiling tile  0.6096 m square  (2 ft mineral-fibre lay-in tile, one tile per texture)
  Carpet        derived from Poly Haven 'dirty_carpet' (CC0) structure maps, recoloured
  Macro         2.0 m period low-frequency variation used to break tiling in all materials

Outputs (Art/Generated/Textures):
  T_<Name>_BaseColor.png  sRGB
  T_<Name>_Normal_GL.png  OpenGL convention (Blender)
  T_<Name>_Normal_DX.png  DirectX convention (Unreal)
  T_<Name>_ORM.png        R = ambient occlusion, G = roughness, B = metallic (Unreal packing)
  T_<Name>_Roughness.png, T_<Name>_Height.png (linear)

Usage: python Tools/Textures/generate_level0_textures.py [--size 2048] [--seed 1]
Requires numpy and Pillow.
"""
import argparse
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


# ---------------------------------------------------------------- helpers
def periodic_noise(rng, size, freq_lo, freq_hi, power=1.0):
    """Seamless band-limited noise in [-1, 1]. Frequencies are in cycles per texture."""
    white = rng.standard_normal((size, size))
    f = np.fft.fftfreq(size) * size
    fx, fy = np.meshgrid(f, f)
    r = np.sqrt(fx * fx + fy * fy)
    mask = ((r >= freq_lo) & (r <= freq_hi)).astype(np.float64)
    mask[r > 0] *= r[r > 0] ** (-power)
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * mask))
    out -= out.mean()
    m = np.abs(out).max()
    return out / m if m > 0 else out


def blur_periodic(img, sigma_px):
    size = img.shape[0]
    f = np.fft.fftfreq(size)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2 * (np.pi ** 2) * (sigma_px ** 2) * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(img) * g))


def height_to_normal(height, strength, texel_m):
    """Height in metres -> tangent-space normal (OpenGL, +Y up) using periodic central differences."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) / (2 * texel_m)
    dy = (np.roll(height, 1, axis=0) - np.roll(height, -1, axis=0)) / (2 * texel_m)  # image rows go down
    n = np.stack([-dx * strength, -dy * strength, np.ones_like(height)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n


def srgb_to_linear(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def save_rgb(path, rgb01):
    Image.fromarray((np.clip(rgb01, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(path, optimize=True)


def save_gray(path, g01, bits16=False):
    if bits16:
        Image.fromarray((np.clip(g01, 0, 1) * 65535 + 0.5).astype(np.uint16)).save(path)
    else:
        Image.fromarray((np.clip(g01, 0, 1) * 255 + 0.5).astype(np.uint8), "L").save(path, optimize=True)


def write_set(out, name, base_linear, height_m, rough, ao, texel_m, normal_strength=1.0, metallic=None):
    base = linear_to_srgb(base_linear)
    save_rgb(os.path.join(out, f"T_{name}_BaseColor.png"), base)
    n = height_to_normal(height_m, normal_strength, texel_m)
    gl = n * 0.5 + 0.5
    dx = gl.copy()
    dx[..., 1] = 1.0 - dx[..., 1]
    save_rgb(os.path.join(out, f"T_{name}_Normal_GL.png"), gl)
    save_rgb(os.path.join(out, f"T_{name}_Normal_DX.png"), dx)
    save_gray(os.path.join(out, f"T_{name}_Roughness.png"), rough)
    h = height_m - height_m.min()
    save_gray(os.path.join(out, f"T_{name}_Height.png"), h / max(h.max(), 1e-9), bits16=True)
    m = np.zeros_like(rough) if metallic is None else metallic
    save_rgb(os.path.join(out, f"T_{name}_ORM.png"), np.stack([ao, rough, m], axis=-1))
    print(f"  {name}: albedo mean (linear) = {base_linear.reshape(-1, 3).mean(0).round(3)}, roughness mean = {rough.mean():.2f}")


# ---------------------------------------------------------------- wallpaper
def wallpaper(rng, size, out):
    """Aged warm-yellow paper with a quiet vertical stripe-and-motif print. Original design."""
    width_m = 0.53
    texel = width_m / size
    y, x = np.mgrid[0:size, 0:size] / size  # 0..1 over one repeat

    # Stripe print: 8 stripe pairs per repeat, broad band + thin pinstripe.
    stripes = 8
    sx = (x * stripes) % 1.0
    broad = ((sx > 0.08) & (sx < 0.50)).astype(np.float64)
    pin = (np.abs(sx - 0.75) < 0.012).astype(np.float64)
    # Small repeating diamond motif on the pin stripe column, 16 per repeat vertically.
    my = (y * 16) % 1.0
    diamond = np.clip(1.0 - (np.abs(sx - 0.75) * 30 + np.abs(my - 0.5) * 6), 0, 1)
    diamond = (diamond > 0.35).astype(np.float64)
    print_layer = blur_periodic(0.55 * broad + 0.9 * pin + 1.0 * diamond, 1.2)

    paper_fibre = periodic_noise(rng, size, 64, size // 2, 0.5)
    mottling = periodic_noise(rng, size, 1, 6, 1.0)
    streaks = blur_periodic(periodic_noise(rng, size, 2, 40, 0.6), 2.0)
    streaks = blur_periodic(np.repeat(streaks[:1, :], size, axis=0) * 0.6 + streaks * 0.4, 3.0)  # vertical runs

    base = srgb_to_linear(np.array([0.80, 0.73, 0.47]))  # pale, aged mono-yellow; final tint is a material parameter
    ink = srgb_to_linear(np.array([0.69, 0.61, 0.37]))
    k = np.clip(print_layer, 0, 1)[..., None] * 0.42
    col = base * (1 - k) + ink * k
    shade = 1.0 + 0.035 * paper_fibre + 0.05 * mottling + 0.03 * streaks
    col = col * shade[..., None]

    # Roll seam at the texture edge: slightly darker, tiny ridge.
    seam = np.exp(-((np.minimum(x, 1 - x) * size) ** 2) / 4.0)
    col *= (1 - 0.06 * seam)[..., None]

    height = 0.00004 * paper_fibre + 0.00003 * k[..., 0] / 0.42 + 0.00006 * seam
    rough = np.clip(0.62 + 0.05 * paper_fibre - 0.05 * (k[..., 0] / 0.42) + 0.04 * mottling, 0, 1)
    ao = np.clip(1.0 - 0.1 * seam, 0, 1)
    write_set(out, "L0_Wallpaper", col, height, rough, ao, texel, normal_strength=2.0)


# ---------------------------------------------------------------- ceiling tile
def ceiling_tile(rng, size, out):
    """2 ft mineral-fibre lay-in tile with fissures and pinholes, bevelled edge. Original design."""
    tile_m = 0.6096
    texel = tile_m / size
    y, x = np.mgrid[0:size, 0:size] / size

    edge = np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y)) * tile_m  # metres to nearest edge
    bevel = np.clip(edge / 0.008, 0, 1) ** 0.6  # 8 mm bevel

    # Fissures: thresholded ridges of band-limited noise.
    n1 = periodic_noise(rng, size, 20, 60, 0.3)
    fissure = np.clip(1.0 - np.abs(n1) * 14.0, 0, 1) * (periodic_noise(rng, size, 4, 12, 0.5) > 0.0)
    # Pinholes
    holes = (rng.random((size, size)) > 0.9985).astype(np.float64)
    holes = np.clip(blur_periodic(holes, 1.3) * 25, 0, 1)
    surface = periodic_noise(rng, size, 80, size // 2, 0.3)

    height = 0.003 * bevel - 0.0012 * fissure - 0.0015 * holes + 0.0002 * surface
    base = srgb_to_linear(np.array([0.86, 0.83, 0.74]))  # slightly yellowed off-white
    dirt = 0.5 + 0.5 * periodic_noise(rng, size, 1, 4, 1.0)
    col = base * (1.0 - 0.05 * dirt - 0.25 * fissure - 0.35 * holes)[..., None]
    rough = np.clip(0.92 - 0.04 * fissure, 0, 1)
    ao = np.clip(1.0 - 0.45 * fissure - 0.6 * holes - 0.25 * (1 - bevel), 0, 1)
    write_set(out, "L0_CeilingTile", col, height, rough, ao, texel, normal_strength=1.0)


# ---------------------------------------------------------------- carpet
def carpet(size, out):
    src = os.path.join(ROOT, "Art", "Downloads", "polyhaven", "dirty_carpet")
    if not os.path.isdir(src):
        print("  carpet skipped: run Tools/Textures/fetch_polyhaven.py first")
        return
    load = lambda n, mode: Image.open(os.path.join(src, f"dirty_carpet_{n}_2k.png")).convert(mode).resize((size, size), Image.LANCZOS)
    diff = srgb_to_linear(np.asarray(load("diff", "RGB"), dtype=np.float64) / 255.0)
    lum = diff @ np.array([0.2126, 0.7152, 0.0722])
    # The source has bright yellow fleck rows that would read as stripes when tiled:
    # suppress pixels whose hue deviates from the brown base before using luminance as detail.
    chroma = diff[..., 0] + diff[..., 1] - 2.0 * diff[..., 2]
    fleck = np.clip((chroma - np.percentile(chroma, 80)) / (np.percentile(chroma, 99) - np.percentile(chroma, 80) + 1e-9), 0, 1)
    detail = lum / np.median(lum)
    detail = detail * (1 - fleck) + np.minimum(detail, 1.0) * fleck
    detail = np.clip(1.0 + (detail - 1.0) * 0.5, 0.6, 1.25)
    target = srgb_to_linear(np.array([0.58, 0.50, 0.33]))  # damp beige-mustard Level 0 carpet
    col = target * detail[..., None]
    rough = np.asarray(load("rough", "L"), dtype=np.float64) / 255.0
    rough = np.clip(0.80 + (rough - rough.mean()) * 0.6, 0, 1)  # damp pile: matte but not fully diffuse
    ao = np.asarray(load("ao", "L"), dtype=np.float64) / 255.0
    disp = np.asarray(load("disp", "L"), dtype=np.float64) / 255.0
    height = (disp - disp.mean()) * 0.004  # ~4 mm pile relief
    write_set(out, "L0_Carpet", col, height, rough, ao, 0.6 / size, normal_strength=1.0)


# ---------------------------------------------------------------- macro variation
def macro(rng, size, out):
    r = 0.5 + 0.5 * periodic_noise(rng, size, 1, 3, 1.0)
    g = 0.5 + 0.5 * periodic_noise(rng, size, 3, 8, 1.0)
    b = 0.5 + 0.5 * periodic_noise(rng, size, 8, 24, 1.0)
    save_rgb(os.path.join(out, "T_Macro_Variation.png"), np.stack([r, g, b], -1))
    print("  Macro_Variation")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=2048)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--out", default=os.path.join(ROOT, "Art", "Generated", "Textures"))
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    rng = np.random.default_rng(a.seed)
    wallpaper(rng, a.size, a.out)
    ceiling_tile(rng, a.size // 2, a.out)
    carpet(a.size, a.out)
    macro(rng, 1024, a.out)


if __name__ == "__main__":
    main()
