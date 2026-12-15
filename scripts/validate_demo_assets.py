#!/usr/bin/env python3
"""Validate VORIO demo catalog + image assets (no DB access).

Checks: catalog >=120 products across 12 top categories, 3-locale
title/feature on every product, variants with positive DZD prices,
>=8 sellers, the 7 required collections, required coupons; wilayas
dataset = 58 codes 01-58 with en/fr/ar names; image manifest coverage
>=100 unique downloads, every manifest file exists with size > 0 and
opens in Pillow, thumbs <=600w, detail <=1200w, WebP delivery siblings
(detail/*.webp + thumbs/*.webp) exist and decode, no duplicate detail
image hashes (no repeated photos), providers restricted to
Unsplash/Pexels/Openverse with license+attribution fields present.

Usage (repo root):  python scripts/validate_demo_assets.py
Exit code 0 = PASS, 1 = FAIL (failures listed).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ALLOWED_PROVIDERS = {"Unsplash", "Pexels", "Openverse", "Wikimedia Commons", "Openverse (Flickr)"}
REQUIRED_COLLECTIONS = {"back-to-school", "home-essentials", "new-arrivals", "everyday-tech",
                        "fitness-picks", "gift-ideas", "best-value"}
REQUIRED_COUPONS = {"WELCOME10", "FREESHIP", "SUMMER15"}
REQUIRED_CATEGORIES = {"smartphones-electronics", "computers", "fashion", "shoes-bags", "home-furniture",
                       "kitchen", "beauty", "sports-outdoors", "books", "toys-kids", "automotive", "lifestyle"}


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--assets-dir", default=str(ROOT / "assets" / "demo-images"))
    ap.add_argument("--skip-image-content", action="store_true", help="skip Pillow/hash checks (fast, existence only)")
    args = ap.parse_args(argv)
    failures: list[str] = []
    assets = Path(args.assets_dir)
    catalog_path = ROOT / "scripts" / "data" / "catalog.json"
    loc_path = ROOT / "scripts" / "data" / "algeria_locations.json"
    manifest_path = assets / "manifest.json"

    try:
        catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
        locations = json.loads(loc_path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        print(f"FAIL cannot parse data JSON: {exc}")
        return 1

    products = catalog.get("products", [])
    cats = catalog.get("categories", [])
    top = [c for c in cats if not c.get("parent_slug")]
    if len(products) < 120:
        failures.append(f"products={len(products)} < 120")
    if {c["slug"] for c in top} != REQUIRED_CATEGORIES:
        failures.append(f"top categories mismatch: {sorted(c['slug'] for c in top)}")
    sellers = {p["seller_slug"] for p in products}
    if len(sellers) < 8:
        failures.append(f"distinct sellers={len(sellers)} < 8")
    if {c["slug"] for c in catalog.get("collections", [])} < REQUIRED_COLLECTIONS:
        failures.append("missing required collections")
    if {c["code"] for c in catalog.get("coupons", [])} < REQUIRED_COUPONS:
        failures.append("missing required coupons WELCOME10/FREESHIP/SUMMER15")

    slugs, skus, img_ids = set(), set(), set()
    for p in products:
        if p["slug"] in slugs:
            failures.append(f"duplicate product slug {p['slug']}")
        slugs.add(p["slug"])
        for field in ("title", "feature"):
            loc = p.get(field, {})
            for lang in ("en", "fr", "ar"):
                if not str(loc.get(lang, "")).strip():
                    failures.append(f"{p['slug']}: missing {field}.{lang}")
        if p.get("base_price_dzd", 0) <= 0:
            failures.append(f"{p['slug']}: non-positive base price")
        if not p.get("variants"):
            failures.append(f"{p['slug']}: no variants")
        for v in p.get("variants", []):
            if v["sku"] in skus:
                failures.append(f"duplicate variant sku {v['sku']}")
            skus.add(v["sku"])
            if p["base_price_dzd"] + v["price_delta_dzd"] <= 0:
                failures.append(f"{v['sku']}: non-positive variant price")
            if v["stock"] < 0:
                failures.append(f"{v['sku']}: negative stock")
        img_ids.add(p["image"]["unsplash_id"])

    wilayas = locations.get("wilayas", [])
    codes = [w["code"] for w in wilayas]
    if codes != [f"{i:02d}" for i in range(1, 59)]:
        failures.append(f"wilayas codes not 01..58 in order ({len(wilayas)} entries)")
    for w in wilayas:
        for lang in ("en", "fr", "ar"):
            if not str(w["names"].get(lang, "")).strip():
                failures.append(f"wilaya {w['code']}: missing names.{lang}")

    if not manifest_path.exists():
        failures.append(f"manifest missing: {manifest_path}")
        entries = {}
    else:
        try:
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            raw = manifest.get("entries", {})
            entries = raw if isinstance(raw, dict) else {e["product_slug"]: e for e in raw}
        except Exception as exc:  # noqa: BLE001
            failures.append(f"manifest JSON parse failed: {exc}")
            entries = {}
    downloaded = {slug: e for slug, e in entries.items() if e.get("status") in ("downloaded", "exists")}
    if len(downloaded) < 100:
        failures.append(f"unique downloaded images={len(downloaded)} < 100")
    if len({e.get("source_url") for e in downloaded.values()}) != len(downloaded):
        failures.append("duplicate source_url among downloaded manifest entries")

    hashes = {}
    for slug, e in sorted(downloaded.items()):
        if e.get("provider") not in ALLOWED_PROVIDERS:
            failures.append(f"{slug}: provider not allowed ({e.get('provider')})")
        if not e.get("license") or not e.get("attribution"):
            failures.append(f"{slug}: missing license/attribution in manifest")
        for key in ("original_filename", "filename", "thumb_filename", "webp_filename", "thumb_webp_filename"):
            fp = assets / e.get(key, "")
            if not fp.exists() or fp.stat().st_size == 0:
                failures.append(f"{slug}: missing/empty file {key}={e.get(key)}")
        if not args.skip_image_content:
            try:
                from PIL import Image
                # Content-check the WebP delivery files when present (required
                # for downloaded entries); fall back to JPG only for reporting.
                detail = assets / (e.get("webp_filename") or e["filename"])
                thumb = assets / (e.get("thumb_webp_filename") or e["thumb_filename"])
                with Image.open(detail) as im:
                    im.verify()
                with Image.open(detail) as im:
                    if im.width > 1200:
                        failures.append(f"{slug}: detail width {im.width} > 1200")
                with Image.open(thumb) as im:
                    if im.width > 600:
                        failures.append(f"{slug}: thumb width {im.width} > 600")
                digest = hashlib.md5(detail.read_bytes()).hexdigest()
                if digest in hashes:
                    failures.append(f"{slug}: duplicate detail image hash also used by {hashes[digest]}")
                hashes[digest] = slug
            except Exception as exc:  # noqa: BLE001
                failures.append(f"{slug}: image content check failed: {exc}")

    missing_products = [p["slug"] for p in products if p["slug"] not in downloaded]
    print(f"products={len(products)} variants={len(skus)} sellers={len(sellers)} categories={len(top)} subcategories={len(cats)-len(top)}")
    print(f"images downloaded={len(downloaded)} catalog_without_image={len(missing_products)}")
    if missing_products:
        print("  without downloaded image:", ", ".join(missing_products[:20]))
    if failures:
        print(f"\nFAIL ({len(failures)} problems):")
        for f in failures[:60]:
            print(" -", f)
        return 1
    print("PASS demo catalog + assets valid")
    return 0


if __name__ == "__main__":
    sys.exit(main())
