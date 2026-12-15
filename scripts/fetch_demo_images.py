#!/usr/bin/env python3
"""Download REAL demo product photos (Unsplash CDN) into managed storage.

Reads scripts/data/catalog.json, downloads each product's source_url,
writes three sizes under assets/demo-images/:
  originals/<slug>.jpg   (as downloaded, ~1600w)
  detail/<slug>.jpg      (max 1200w)
  thumbs/<slug>.jpg      (max 600w)
and (re)writes assets/demo-images/manifest.json with license + attribution
per entry. Failed downloads are recorded honestly with status="failed"
(old files are left untouched unless --force is given).

Usage (from repo root):
  python scripts/fetch_demo_images.py [--force] [--only SLUG ...] [--workers 8]
"""
from __future__ import annotations

import argparse
import io
import json
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

import requests
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "scripts" / "data" / "catalog.json"
OUT = ROOT / "assets" / "demo-images"
MANIFEST = OUT / "manifest.json"
LICENSE_TEXT = "Unsplash License (https://unsplash.com/license)"
HEADERS = {"User-Agent": "VORIO-demo-seed/1.0 (+https://images.unsplash.com)"}


def load_manifest() -> dict:
    if MANIFEST.exists():
        try:
            return json.loads(MANIFEST.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {"version": 1, "provider_policy": "Real photography only (Unsplash/Pexels/Openverse). No AI images, no watermarks.", "entries": {}}


def save_resized(img: Image.Image, dest: Path, max_w: int, quality: int = 85) -> dict:
    if img.width > max_w:
        h = round(img.height * max_w / img.width)
        resized = img.resize((max_w, h), Image.LANCZOS)
    else:
        resized = img
    resized.save(dest, "JPEG", quality=quality, optimize=True)
    return {"width": resized.width, "height": resized.height, "bytes": dest.stat().st_size}


def process(product: dict, force: bool) -> dict:
    slug = product["slug"]
    src = product["image"]["source_url"]
    provider = product["image"].get("provider", "Unsplash")
    entry = {
        "product_slug": slug,
        "filename": f"detail/{slug}.jpg",
        "original_filename": f"originals/{slug}.jpg",
        "thumb_filename": f"thumbs/{slug}.jpg",
        "source_url": src,
        "provider": provider,
        "license": LICENSE_TEXT if provider == "Unsplash" else f"{provider} license (see source_url)",
        "attribution": f"Photo via {provider} (photo id {product['image'].get('unsplash_id','')}); credit the photographer on the source page. Downloaded for VORIO demo catalog.",
        "status": "pending",
    }
    detail = OUT / "detail" / f"{slug}.jpg"
    if detail.exists() and not force:
        entry["status"] = "exists"
        return entry
    last_err = None
    for attempt in range(3):
        try:
            r = requests.get(src, headers=HEADERS, timeout=60)
            r.raise_for_status()
            img = Image.open(io.BytesIO(r.content))
            img.load()
            img = img.convert("RGB")
            for sub, max_w, q in (("originals", 100000, 88), ("detail", 1200, 87), ("thumbs", 600, 82)):
                dest = OUT / sub / f"{slug}.jpg"
                dest.parent.mkdir(parents=True, exist_ok=True)
                info = save_resized(img, dest, max_w, q)
                if sub == "detail":
                    entry.update({f"detail_{k}": v for k, v in info.items()})
                if sub == "thumbs":
                    entry.update({f"thumb_{k}": v for k, v in info.items()})
            entry["width"], entry["height"] = img.width, img.height
            entry["status"] = "downloaded"
            return entry
        except Exception as exc:  # noqa: BLE001 - record and continue with other products
            last_err = f"{type(exc).__name__}: {exc}"
    entry["status"] = "failed"
    entry["error"] = last_err
    return entry


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--force", action="store_true", help="redownload even if files exist")
    ap.add_argument("--only", nargs="*", default=None, help="only these product slugs")
    ap.add_argument("--workers", type=int, default=8)
    args = ap.parse_args(argv)

    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    products = catalog["products"]
    if args.only:
        wanted = set(args.only)
        products = [p for p in products if p["slug"] in wanted]
    manifest = load_manifest()
    entries = manifest.setdefault("entries", {})
    done = failed = 0
    with ThreadPoolExecutor(max_workers=args.workers) as ex:
        futs = {ex.submit(process, p, args.force): p["slug"] for p in products}
        for fut in as_completed(futs):
            entry = fut.result()
            entries[entry["product_slug"]] = entry
            if entry["status"] == "failed":
                failed += 1
                print(f"FAIL {entry['product_slug']}: {entry.get('error')}", flush=True)
            else:
                done += 1
                print(f"ok   {entry['product_slug']} ({entry['status']})", flush=True)
    manifest["generated_from"] = "scripts/data/catalog.json"
    manifest["entry_count"] = len(entries)
    manifest["downloaded_count"] = sum(1 for e in entries.values() if e["status"] in ("downloaded", "exists"))
    manifest["failed_count"] = sum(1 for e in entries.values() if e["status"] == "failed")
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\nmanifest: {MANIFEST}\nentries={manifest['entry_count']} ok={done} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
