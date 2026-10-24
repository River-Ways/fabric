#!/usr/bin/env python3
"""Measure the FULL contract against live, not just the frontend-referenced subset.

Why this exists
---------------
`verify_production_contract.py` probes the objects the **frontend references**.
That is the right scope for "is the app broken?", but it is the wrong scope for
"has production converged to the canonical contract?". A table can be in the
contract, genuinely absent live, and invisible to that probe because no client
code names it — which is exactly the CL-53 gap.

This probe walks every table and view in the contract and classifies each:

  present            the object answers PostgREST
  absent             PGRST205 / "in the schema cache" — it does not exist
  present_unreadable an auth/permission response — it exists but this key cannot
                     read it (the CL-45 lesson: a 404/401 is NOT proof of absence)
  unverified         an answer that classifies neither way

An object is only called `absent` on positive evidence of absence. Anything
inconclusive is `unverified` and never counts as healthy.

Read-only. Needs only the publishable key, which ships in the client bundle by
design (RLS is the boundary).

Usage:
  eval "$(node scripts/lib/live-bundle-env.mjs)"
  python3 scripts/probe_full_contract_catalog.py --json /tmp/full_catalog.json
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parents[1]
CONTRACT = ROOT / "supabase" / "contract" / "production_contract.json"

ABSENT_RX = re.compile(r"schema cache|does not exist|PGRST205|PGRST202", re.I)
UNREADABLE_RX = re.compile(r"permission denied|not authorized|JWT|401|403", re.I)


def probe(base: str, key: str, name: str, attempts: int = 3) -> tuple[str, int, str]:
    """Return (verdict, http_status, detail)."""
    url = f"{base}/rest/v1/{name}?limit=0"
    req = urllib.request.Request(
        url,
        headers={
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Accept": "application/json",
        },
    )
    for attempt in range(attempts):
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                return "present", r.status, ""
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", "replace")[:400]
            if e.code == 429:  # rate limited — back off and retry
                time.sleep(1.5 * (attempt + 1))
                continue
            if e.code == 404:
                if ABSENT_RX.search(body):
                    return "absent", e.code, body[:200]
                return "unverified", e.code, body[:200]
            if e.code in (401, 403):
                return "present_unreadable", e.code, body[:200]
            return "unverified", e.code, body[:200]
        except Exception as e:  # noqa: BLE001 - network shape varies
            if attempt == attempts - 1:
                return "unverified", 0, f"{type(e).__name__}: {e}"[:200]
            time.sleep(0.5 * (attempt + 1))
    return "unverified", 429, "rate limited after retries"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", dest="json_out", default="/tmp/full_catalog.json")
    ap.add_argument("--workers", type=int, default=5)
    args = ap.parse_args()

    base = (sys.argv and __import__("os").environ.get("SUPABASE_URL", "")) or ""
    base = base.rstrip("/")
    key = __import__("os").environ.get("SUPABASE_ANON_KEY", "")
    if not base or not key:
        print("ERROR: set SUPABASE_URL and SUPABASE_ANON_KEY", file=sys.stderr)
        return 2

    contract = json.loads(CONTRACT.read_text())
    objs = contract["objects"] if isinstance(contract, dict) and "objects" in contract else contract
    targets = [o for o in objs if o.get("kind") in ("table", "view")]
    print(f"probing {len(targets)} tables/views against {base}", file=sys.stderr)

    results = {}
    done = 0

    def work(o):
        nonlocal done
        name = o["name"]
        verdict, status, detail = probe(base, key, name)
        done += 1
        if done % 50 == 0:
            print(f"  {done}/{len(targets)}", file=sys.stderr)
        return name, {
            "kind": o.get("kind"),
            "defined_in": o.get("defined_in"),
            "frontend_referenced": o.get("frontend_referenced"),
            "repairable": o.get("repairable"),
            "verdict": verdict,
            "http": status,
            "detail": detail,
        }

    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        for name, info in pool.map(work, targets):
            results[name] = info

    buckets: dict[str, list[str]] = {}
    for name, info in results.items():
        buckets.setdefault(info["verdict"], []).append(name)

    # An absent object the frontend references is a live user-facing defect.
    absent_referenced = sorted(
        n for n in buckets.get("absent", []) if results[n]["frontend_referenced"]
    )
    absent_unreferenced = sorted(
        n for n in buckets.get("absent", []) if not results[n]["frontend_referenced"]
    )

    report = {
        "target": base,
        "scope": "full contract (tables + views)",
        "summary": {
            "probed": len(targets),
            "present": len(buckets.get("present", [])),
            "absent": len(buckets.get("absent", [])),
            "present_unreadable": len(buckets.get("present_unreadable", [])),
            "unverified": len(buckets.get("unverified", [])),
            "absent_referenced": len(absent_referenced),
            "absent_unreferenced": len(absent_unreferenced),
        },
        "absent_referenced": absent_referenced,
        "absent_unreferenced": absent_unreferenced,
        "results": results,
    }
    pathlib.Path(args.json_out).write_text(json.dumps(report, indent=2, sort_keys=True))

    s = report["summary"]
    print(f"\nprobed              : {s['probed']}")
    print(f"  present           : {s['present']}")
    print(f"  absent            : {s['absent']}  (referenced={s['absent_referenced']}, "
          f"unreferenced={s['absent_unreferenced']})")
    print(f"  present_unreadable: {s['present_unreadable']}")
    print(f"  unverified        : {s['unverified']}")
    print(f"\nwrote {args.json_out}")
    # Nonzero only when a *referenced* object is absent — that is a live defect.
    return 1 if absent_referenced else 0


if __name__ == "__main__":
    raise SystemExit(main())
