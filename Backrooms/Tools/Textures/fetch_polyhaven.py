#!/usr/bin/env python3
"""Download the CC0 Poly Haven textures used by the project, verified by MD5.

The binary files are not committed (see .gitignore); this script reproduces them exactly.
Poly Haven assets are CC0 (https://polyhaven.com/license). Attribution is not required,
but we record author and source in docs/ASSETS.md anyway.

Usage:  python3 Tools/Textures/fetch_polyhaven.py [--res 2k] [--out Art/Downloads/polyhaven]
"""
import argparse
import hashlib
import json
import os
import sys
import urllib.request

# asset id -> Poly Haven map names to fetch. Kept minimal on purpose.
MANIFEST = {
    # Level 0 carpet base. Tinted towards the Level 0 colour in the material, not in the texture.
    "dirty_carpet": ["Diffuse", "nor_gl", "Rough", "AO", "Displacement"],
}

API = "https://api.polyhaven.com/files/{}"
USER_AGENT = "BackroomsAssetFetcher/1.0"


def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def download(url, path, md5):
    if os.path.exists(path) and md5 and hashlib.md5(open(path, "rb").read()).hexdigest() == md5:
        print("  ok (cached)", os.path.basename(path))
        return
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=300) as r:
        data = r.read()
    got = hashlib.md5(data).hexdigest()
    if md5 and got != md5:
        sys.exit(f"MD5 mismatch for {url}: expected {md5}, got {got}")
    with open(path, "wb") as f:
        f.write(data)
    print("  downloaded", os.path.basename(path), f"({len(data) // 1024} KiB)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--res", default="2k", choices=["1k", "2k", "4k"])
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "..", "..", "Art", "Downloads", "polyhaven"))
    args = ap.parse_args()

    for asset, maps in MANIFEST.items():
        print(asset)
        files = fetch_json(API.format(asset))
        out_dir = os.path.join(args.out, asset)
        os.makedirs(out_dir, exist_ok=True)
        for m in maps:
            entry = files[m][args.res]
            fmt = "png" if "png" in entry else next(iter(entry))
            info = entry[fmt]
            name = os.path.basename(info["url"])
            download(info["url"], os.path.join(out_dir, name), info.get("md5"))


if __name__ == "__main__":
    main()
