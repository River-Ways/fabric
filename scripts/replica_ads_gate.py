#!/usr/bin/env python3
"""Read-only Replica-inspired Avenize route inventory and evidence gate.

Usage: python3 scripts/replica_ads_gate.py [--out-dir path] [--strict]
No network, dependencies, production writes or credentials required.
"""
import argparse
import csv
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ROUTE_RE = re.compile(r'<Route\b[^>]*\bpath=["\']([^"\']+)["\'][^>]*>', re.S)
ELEMENT_RE = re.compile(r'\belement=\{([^}]+)\}', re.S)
CRITICAL = ("crm", "finance", "people", "project", "subscription", "login", "signup", "admin", "security", "notifications", "payroll", "payments", "onboarding", "organization", "hr", "export", "audit-log")
DEFERRED = ("marketplace",)

def inventory(source: str):
    rows = []
    seen = set()
    parent = ""
    for match in ROUTE_RE.finditer(source):
        raw_path = match.group(1)
        tag = match.group(0)
        # The /app shell owns relative child routes in the current App.tsx.
        # This is a conservative source inventory, not a React Router parser.
        if raw_path == "/app":
            parent = "/app"
        elif raw_path.startswith("/"):
            parent = ""
        path = (parent.rstrip("/") + "/" + raw_path.lstrip("/")) if parent and not raw_path.startswith("/") else raw_path
        is_redirect = bool(re.search(r"<Navigate\\b", tag))
        # Deduplicate resolved paths; no runtime route resolution is claimed.
        if path in seen:
            continue
        seen.add(path)
        element = ELEMENT_RE.search(tag)
        module = (path.removeprefix("/app/").split("/")[0] if path.startswith("/app/") else path.strip("/").split("/")[0]) or "public"
        segments = tuple(segment.lower() for segment in path.strip("/").split("/"))
        priority = "must" if any(segment in CRITICAL for segment in segments) else "should"
        status = "deferred" if any(segment in DEFERRED for segment in segments) else "untested"
        if is_redirect:
            priority = "should"  # A redirect is not evidence of a functioning destination
        rows.append({"route": path, "module": module, "priority": priority,
                     "status": status, "component_expression": " ".join(element.group(1).split()) if element else "",
                     "source": "src/App.tsx", "evidence": "", "notes": "Redirect only; destination requires separate verification" if is_redirect else "Static route inventory; not a runtime verification"})
    return rows

def evaluate(rows):
    active = [r for r in rows if r["status"] != "deferred"]
    must = [r for r in active if r["priority"] == "must"]
    verified = [r for r in must if r["status"] == "verified" and str(r.get("evidence") or "").strip()]
    return {"routes_inventoried": len(rows), "must_routes": len(must),
            "must_verified_with_evidence": len(verified),
            "ads_gate": "NO-GO" if len(verified) != len(must) or not must else "REQUIRES_EXTERNAL_GATE_EVIDENCE"}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default="replica/ads-gate")
    parser.add_argument("--strict", action="store_true", help="Fail when any must-have lacks verification")
    args = parser.parse_args()
    source = ROOT / "src/App.tsx"
    if not source.is_file():
        parser.error("src/App.tsx not found")
    rows = inventory(source.read_text(encoding="utf-8"))
    if not rows:
        parser.error("No routes found; route inventory cannot be trusted")
    dest = (ROOT / args.out_dir).resolve()
    if not dest.is_relative_to(ROOT):
        parser.error("Output must remain inside repository")
    dest.mkdir(parents=True, exist_ok=True)
    with (dest / "features.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    summary = evaluate(rows)
    (dest / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary, indent=2))
    if args.strict and summary["ads_gate"] != "REQUIRES_EXTERNAL_GATE_EVIDENCE":
        raise SystemExit(1)

if __name__ == "__main__":
    main()
