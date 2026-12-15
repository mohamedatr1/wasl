#!/usr/bin/env python3
"""Generate WebP delivery siblings for the demo catalogue photography.

For every downloaded manifest entry this writes:
  assets/demo-images/detail/<slug>.webp   (from detail/<slug>.jpg, quality 78)
  assets/demo-images/thumbs/<slug>.webp   (from thumbs/<slug>.jpg, quality 80)
Dimensions are preserved (detail already <=1200w, thumbs already <=600w).
JPG files and originals/ are left untouched (archive/source).

manifest.json is updated in place: per-entry webp filename/size/dimension
fields are added (license/source/attribution fields are preserved) and
top-level size totals are regenerated. Re-runs skip existing .webp files
unless --force is given.

Usage (repo root, system Python with Pillow — the backend venv has no Pillow):
  python scripts/convert_webp.py [--force] [--dry-run]
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets" / "demo-images"
MANIFEST = ASSETS / "manifest.json"
DETAIL_QUALITY = 78
THUMB_QUALITY = 80


def convert_one(src: Path, quality: int, force: bool) -> dict | None:
    """Convert src(.jpg) -> src.with_suffix('.webp'); return size info."""
    dest = src.with_suffix(".webp")
    if dest.exists() and dest.stat().st_size > 0 and not force:
        with Image.open(dest) as im:
            return {"width": im.width, "height": im.height, "bytes": dest.stat().st_size}
    with Image.open(src) as im:
        im.load()
        rgb = im.convert("RGB")
        width, height = rgb.width, rgb.height
        rgb.save(dest, "WEBP", quality=quality, method=4)
    return {"width": width, "height": height, "bytes": dest.stat().st_size}


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--force", action="store_true", help="regenerate existing .webp files")
    ap.add_argument("--dry-run", action="store_true", help="report what would be converted, write nothing")
    args = ap.parse_args(argv)

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    entries = manifest.get("entries", {})
    if isinstance(entries, list):
        entries = {e["product_slug"]: e for e in entries}
    downloaded = {s: e for s, e in entries.items() if e.get("status") in ("downloaded", "exists")}

    totals = {"detail_jpg": 0, "detail_webp": 0, "thumbs_jpg": 0, "thumbs_webp": 0}
    converted = skipped = failed = 0
    failures = []

    for slug in sorted(downloaded):
        entry = downloaded[slug]
        for kind, jpg_key, quality, prefix in (
            ("detail", "filename", DETAIL_QUALITY, "webp"),
            ("thumb", "thumb_filename", THUMB_QUALITY, "thumb_webp"),
        ):
            src = ASSETS / entry.get(jpg_key, "")
            dest = src.with_suffix(".webp")
            jpg_bytes = src.stat().st_size if src.exists() else 0
            totals[f"{'detail' if kind == 'detail' else 'thumbs'}_jpg"] += jpg_bytes
            if args.dry_run:
                print(f"would convert {src.relative_to(ROOT)} -> {dest.relative_to(ROOT)} (q{quality})")
                continue
            try:
                existed = dest.exists() and dest.stat().st_size > 0 and not args.force
                info = convert_one(src, quality, args.force)
                if info is None:
                    raise RuntimeError("conversion returned no info")
                rel = f"{src.parent.name}/{src.stem}.webp"
                if kind == "detail":
                    entry["webp_filename"] = rel
                    entry["webp_width"], entry["webp_height"] = info["width"], info["height"]
                    entry["webp_bytes"] = info["bytes"]
                else:
                    entry["thumb_webp_filename"] = rel
                    entry["thumb_webp_width"], entry["thumb_webp_height"] = info["width"], info["height"]
                    entry["thumb_webp_bytes"] = info["bytes"]
                totals[f"{'detail' if kind == 'detail' else 'thumbs'}_webp"] += info["bytes"]
                if existed:
                    skipped += 1
                else:
                    converted += 1
            except Exception as exc:  # noqa: BLE001 - record and continue
                failed += 1
                failures.append(f"{slug} {kind}: {type(exc).__name__}: {exc}")
                print(f"FAIL {slug} {kind}: {exc}", flush=True)

    def mb(n):
        return round(n / 1048576, 2)

    print(f"\nconverted={converted} skipped_existing={skipped} failed={failed}")
    print(f"detail: jpg {mb(totals['detail_jpg'])} MB -> webp {mb(totals['detail_webp'])} MB")
    print(f"thumbs: jpg {mb(totals['thumbs_jpg'])} MB -> webp {mb(totals['thumbs_webp'])} MB")
    for label, jpg, webp in (("detail", totals["detail_jpg"], totals["detail_webp"]),
                             ("thumbs", totals["thumbs_jpg"], totals["thumbs_webp"])):
        if jpg:
            print(f"{label} savings: {round(100 * (1 - webp / jpg), 1)}%")

    if args.dry_run:
        print("DRY RUN — manifest unchanged, no files written.")
        return 1 if failures else 0

    manifest["entries"] = entries
    manifest["entry_count"] = len(entries)
    manifest["downloaded_count"] = len(downloaded)
    manifest["failed_count"] = sum(1 for e in entries.values() if e.get("status") == "failed")
    manifest["webp_totals"] = {
        "detail_jpg_bytes": totals["detail_jpg"],
        "detail_webp_bytes": totals["detail_webp"],
        "thumbs_jpg_bytes": totals["thumbs_jpg"],
        "thumbs_webp_bytes": totals["thumbs_webp"],
        "detail_savings_pct": round(100 * (1 - totals["detail_webp"] / totals["detail_jpg"]), 1) if totals["detail_jpg"] else None,
        "thumbs_savings_pct": round(100 * (1 - totals["thumbs_webp"] / totals["thumbs_jpg"]), 1) if totals["thumbs_jpg"] else None,
        "detail_quality": DETAIL_QUALITY,
        "thumb_quality": THUMB_QUALITY,
    }
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"manifest updated: {MANIFEST}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
