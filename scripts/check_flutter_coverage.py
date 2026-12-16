"""Fail if Flutter line coverage in apps/mobile/coverage/lcov.info is below --min.

Usage: python scripts/check_flutter_coverage.py [--min 60] [--lcov apps/mobile/coverage/lcov.info]
"""
import argparse
import sys
from pathlib import Path


def main():
    root = Path(__file__).resolve().parents[1]
    ap = argparse.ArgumentParser()
    ap.add_argument("--min", type=float, default=0.0)
    ap.add_argument("--lcov", default=str(root / "apps" / "mobile" / "coverage" / "lcov.info"))
    args = ap.parse_args()
    lcov = Path(args.lcov)
    if not lcov.is_file():
        print(f"lcov not found: {lcov}")
        sys.exit(2)
    lf = lh = 0
    for line in lcov.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("LF:"):
            lf += int(line[3:] or 0)
        elif line.startswith("LH:"):
            lh += int(line[3:] or 0)
    pct = (lh / lf * 100.0) if lf else 0.0
    print(f"Flutter line coverage: {pct:.2f}% ({lh}/{lf} lines) — minimum {args.min:.2f}%")
    if pct < args.min:
        print("FAIL: coverage below threshold")
        sys.exit(1)
    print("PASS: coverage threshold met")


if __name__ == "__main__":
    main()
