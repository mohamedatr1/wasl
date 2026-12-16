"""Local load baseline for the WASL API (stdlib only).

Usage: python scripts/load_test.py [--requests 500] [--concurrency 10] [--out results.json]
Measures latency percentiles for public GET endpoints against a running API
(default http://127.0.0.1:8000). For meaningful throughput numbers run with
RATE_LIMIT_ENABLED=false on the server (documented in docs/PERFORMANCE.md);
otherwise results will be dominated by the production rate limiter (429s are
reported separately, not hidden).
"""
import argparse, json, statistics, time, urllib.request, urllib.error
from concurrent.futures import ThreadPoolExecutor

BASE = "http://127.0.0.1:8000"
ENDPOINTS = [
    ("/api/v1/products?limit=20", 4),
    ("/api/v1/home", 2),
    ("/api/v1/search/suggestions?q=headphones", 2),
    ("/api/v1/products?sort=popularity&limit=20", 1),
    ("/api/v1/categories", 1),
]

def one(path):
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(BASE + path, timeout=30) as r:
            r.read()
            return (time.perf_counter() - t0) * 1000, r.status
    except urllib.error.HTTPError as e:
        return (time.perf_counter() - t0) * 1000, e.code
    except Exception:
        return (time.perf_counter() - t0) * 1000, 0

def pct(sorted_vals, p):
    if not sorted_vals:
        return 0.0
    k = int(round(p / 100 * (len(sorted_vals) - 1)))
    return sorted_vals[max(0, min(k, len(sorted_vals) - 1))]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--requests", type=int, default=500)
    ap.add_argument("--concurrency", type=int, default=10)
    ap.add_argument("--out", default="", help="optional JSON output file")
    args = ap.parse_args()
    paths = []
    cycle = [p for p, w in ENDPOINTS for _ in range(w)]
    for i in range(args.requests):
        paths.append(cycle[i % len(cycle)])
    # warm-up (JIT/connection pools)
    one(ENDPOINTS[0][0])
    t0 = time.time()
    with ThreadPoolExecutor(max_workers=args.concurrency) as ex:
        results = list(ex.map(one, paths))
    elapsed = time.time() - t0
    lat = sorted(ms for ms, _ in results)
    codes = {}
    for _, c in results:
        codes[c] = codes.get(c, 0) + 1
    ok = [ms for ms, c in results if c == 200]
    ok_sorted = sorted(ok)
    out = {
        "requests": len(results), "concurrency": args.concurrency,
        "elapsed_s": round(elapsed, 2),
        "throughput_rps": round(len(results) / elapsed, 1) if elapsed else 0,
        "status_counts": codes,
        "latency_ms_all": {"p50": round(pct(lat, 50), 1), "p95": round(pct(lat, 95), 1), "p99": round(pct(lat, 99), 1), "max": round(max(lat), 1) if lat else 0},
        "latency_ms_ok_only": {"p50": round(pct(ok_sorted, 50), 1), "p95": round(pct(ok_sorted, 95), 1), "p99": round(pct(ok_sorted, 99), 1)} if ok else {},
        "mean_ms": round(statistics.mean(lat), 1) if lat else 0,
    }
    print(json.dumps(out, indent=2))
    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            json.dump(out, f, indent=2)

if __name__ == "__main__":
    main()
