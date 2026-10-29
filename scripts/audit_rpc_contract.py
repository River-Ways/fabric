#!/usr/bin/env python3
"""Read-only RPC contract audit: frontend call arguments vs the LIVE signatures.

Why this exists: a function can be present under the WRONG signature. That is
worse than missing — `CREATE OR REPLACE FUNCTION` cannot replace across identity
arguments, so replaying the chain ADDS an overload, and when a stale overload's
parameter names are a subset of the canonical signature a named-argument call
matches both candidates and PostgreSQL refuses with "Could not choose a best
candidate function". `save_meeting_decision` failed exactly this way.

Object-level checks cannot see it: the function "exists". This compares the
argument NAMES the frontend actually sends against the argument names the live
database accepts.

Verdicts per RPC:
  OK               the live signature accepts every named argument the frontend sends
  MISSING          no function of that name in public
  SIGNATURE_DRIFT  present, but a named argument the frontend sends is not accepted
  NO_NAMED_ARGS    the frontend sends an object but no extractable keys (reported,
                   not asserted — extraction is textual)

Read-only: session opened default_transaction_read_only.
"""
from __future__ import annotations

import json
import os
import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"

# `.rpc('name'` followed within a bounded window by an object literal of keys.
RE_RPC = re.compile(r"\.rpc\(\s*['\"]([a-z_][a-z0-9_]*)['\"]")
RE_KEY = re.compile(r"([A-Za-z_][A-Za-z0-9_]*)\s*:")


def extract_rpc_args() -> dict[str, set[str]]:
    """Map rpc name -> the union of argument keys the frontend passes."""
    out: dict[str, set[str]] = defaultdict(set)
    for path in SRC.rglob("*"):
        if path.suffix not in (".ts", ".tsx"):
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        for m in RE_RPC.finditer(text):
            name = m.group(1)
            out.setdefault(name, set())
            # Take the next `{ ... }` object literal as the argument bag.
            tail = text[m.end(): m.end() + 700]
            brace = tail.find("{")
            if brace == -1:
                continue
            depth = 0
            body = []
            for ch in tail[brace:]:
                if ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
                    if depth == 0:
                        break
                if depth >= 1:
                    body.append(ch)
            blob = "".join(body)
            # Only top-level keys: strip nested braces first.
            top = re.sub(r"\{[^{}]*\}", "", blob)
            for k in RE_KEY.findall(top):
                out[name].add(k)
    return out


def main() -> int:
    dsn = os.environ.get("SUPABASE_DB_URL")
    if not dsn:
        print("ERROR: SUPABASE_DB_URL is not set", file=sys.stderr)
        return 2

    import psycopg2

    conn = psycopg2.connect(dsn)
    conn.set_session(readonly=True, autocommit=True)
    cur = conn.cursor()

    cur.execute(
        """select p.proname, coalesce(p.proargnames, '{}'::text[])
           from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public'"""
    )
    live: dict[str, list[list[str]]] = defaultdict(list)
    for name, argnames in cur.fetchall():
        live[name].append(list(argnames or []))

    refs = extract_rpc_args()

    buckets: dict[str, list] = defaultdict(list)
    for name in sorted(refs):
        wanted = {k for k in refs[name] if k.startswith("p_")}
        if name not in live:
            buckets["MISSING"].append({"rpc": name, "args": sorted(wanted)})
            continue
        if not wanted:
            buckets["NO_NAMED_ARGS"].append({"rpc": name, "args": []})
            continue
        # OK if ANY live overload accepts every named argument we send.
        ok = any(wanted.issubset(set(sig)) for sig in live[name])
        if ok:
            buckets["OK"].append({"rpc": name, "args": sorted(wanted)})
        else:
            best = max(live[name], key=lambda s: len(wanted & set(s)))
            buckets["SIGNATURE_DRIFT"].append(
                {
                    "rpc": name,
                    "sent": sorted(wanted),
                    "unaccepted": sorted(wanted - set(best)),
                    "live_signatures": [sorted(s) for s in live[name]],
                }
            )

    print("=== RPC contract audit (read-only, live DB) ===")
    print(f"frontend RPCs referenced: {len(refs)}\n")
    for k in ("OK", "NO_NAMED_ARGS", "SIGNATURE_DRIFT", "MISSING"):
        print(f"  {k:16} {len(buckets[k])}")

    if buckets["SIGNATURE_DRIFT"]:
        print("\n--- SIGNATURE_DRIFT (a named arg is not accepted) ---")
        for e in buckets["SIGNATURE_DRIFT"]:
            print(f"  {e['rpc']}: sends {e['sent']}")
            print(f"      not accepted: {e['unaccepted']}")
            for s in e["live_signatures"]:
                print(f"      live: ({', '.join(s)})")

    if buckets["MISSING"]:
        print("\n--- MISSING (no such function in public) ---")
        for e in buckets["MISSING"]:
            print(f"  {e['rpc']}  args={e['args']}")

    out = ROOT / "supabase" / "contract" / "rpc_contract_audit.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({k: v for k, v in buckets.items()}, indent=2), encoding="utf-8")
    print(f"\nevidence: {out}")

    return 1 if (buckets["SIGNATURE_DRIFT"] or buckets["MISSING"]) else 0


if __name__ == "__main__":
    raise SystemExit(main())
