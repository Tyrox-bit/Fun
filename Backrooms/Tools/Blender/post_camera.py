"""Camera emulation for look-dev previews: bloom, lateral chromatic aberration, vignette and grain.

The strengths mirror the Unreal post-process defaults in ABRLevel0WorldManager::EnsurePostProcess
(bloom 0.35, vignette 0.25, chromatic aberration subtle, grain off in-engine by default, but a
little grain is kept here because a still image without any noise reads as CG).

Usage: python Tools/Blender/post_camera.py in.png out.png [--bloom 0.35] [--vignette 0.25]
                                           [--ca 0.0012] [--grain 0.010] [--seed 1] [--jpg-quality 92]
Deterministic for a given seed. Needs numpy and Pillow.
"""
import argparse

import numpy as np
from PIL import Image, ImageFilter


def srgb_to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def radial_scale(channel, scale):
    """Resample one channel scaled about the image centre (lateral chromatic aberration)."""
    h, w = channel.shape
    img = Image.fromarray(channel.astype(np.float32), mode="F")
    sw, sh = int(round(w * scale)), int(round(h * scale))
    big = img.resize((sw, sh), Image.BICUBIC)
    left, top = (sw - w) // 2, (sh - h) // 2
    return np.asarray(big.crop((left, top, left + w, top + h)), dtype=np.float32)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("dst")
    ap.add_argument("--bloom", type=float, default=0.35)
    ap.add_argument("--vignette", type=float, default=0.25)
    ap.add_argument("--ca", type=float, default=0.0012, help="relative radial offset of red/blue")
    ap.add_argument("--grain", type=float, default=0.010)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--jpg-quality", type=int, default=92)
    a = ap.parse_args()

    src = np.asarray(Image.open(a.src).convert("RGB"), dtype=np.float32) / 255.0
    lin = srgb_to_linear(src)
    h, w, _ = lin.shape

    # Bloom: soft-knee threshold on display-referred highlights, two blur radii (core + veil).
    lum = lin @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    knee = np.clip((lum - 0.75) / 0.25, 0.0, 1.0)[..., None] ** 2
    bright = (lin * knee * 255.0).clip(0, 255).astype(np.uint8)
    b_img = Image.fromarray(bright)
    core = np.asarray(b_img.filter(ImageFilter.GaussianBlur(w * 0.006)), dtype=np.float32) / 255.0
    veil = np.asarray(b_img.filter(ImageFilter.GaussianBlur(w * 0.03)), dtype=np.float32) / 255.0
    lin = lin + a.bloom * (0.6 * core + 0.4 * veil)

    # Lateral chromatic aberration: red slightly larger, blue slightly smaller towards the edges.
    # Every channel is only ever scaled up, so the crop never samples outside the frame
    # (scaling blue down left an empty border that showed as a yellow edge line).
    if a.ca > 0:
        lin[..., 0] = radial_scale(lin[..., 0], 1.0 + 2.0 * a.ca)
        lin[..., 1] = radial_scale(lin[..., 1], 1.0 + a.ca)

    # Vignette (cos^4-like falloff approximated with a smooth radial curve).
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.hypot((xx - w / 2) / (w / 2), (yy - h / 2) / (w / 2))
    lin *= (1.0 - a.vignette * np.clip(r, 0, 1.6) ** 2.2)[..., None]

    out = linear_to_srgb(lin)

    # Grain in display space, stronger in the mids, monochrome with a touch of chroma.
    if a.grain > 0:
        rng = np.random.default_rng(a.seed)
        g = rng.normal(0.0, 1.0, (h, w, 1)).astype(np.float32)
        c = rng.normal(0.0, 0.35, (h, w, 3)).astype(np.float32)
        l = out.mean(axis=2, keepdims=True)
        amount = a.grain * (0.5 + 2.0 * l * (1.0 - l))
        out = out + amount * (g + c)

    img = Image.fromarray((np.clip(out, 0, 1) * 255.0 + 0.5).astype(np.uint8))
    if a.dst.lower().endswith((".jpg", ".jpeg")):
        img.save(a.dst, quality=a.jpg_quality, subsampling=0)
    else:
        img.save(a.dst)
    print("wrote", a.dst)


if __name__ == "__main__":
    main()
