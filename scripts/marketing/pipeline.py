#!/usr/bin/env python3
"""Validate and report the prospect pipeline.

The pipeline is a CSV, not a document: every prospect carries the evidence that
justifies contacting them, a contact route, and a score. This script refuses to
report on a pipeline that is missing any of those, so the weekly review cannot
quietly become a list of names.

Usage:
    python3 scripts/marketing/pipeline.py                 # weekly report
    python3 scripts/marketing/pipeline.py --check         # validate only
    python3 scripts/marketing/pipeline.py --file X.csv    # another file
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_FILE = ROOT / "marketing" / "prospects.csv"

COLUMNS = [
    "business_name", "sector", "city", "website", "evidence", "contact_route",
    "source", "score_pain", "score_ability", "score_reachability", "score_data",
    "score_timing", "score_total", "stage", "next_action", "next_action_due",
    "owner", "notes",
]
SCORE_COLUMNS = ["score_pain", "score_ability", "score_reachability", "score_data", "score_timing"]
STAGES = ["New", "Contacted", "Conversation", "Qualified", "Demo", "Trial", "Paying", "Lost"]
CONTACTED_STAGES = ["Contacted", "Conversation", "Qualified", "Demo", "Trial", "Paying"]
MIN_SCORE = 8
MIN_EVIDENCE = 20
TARGET_PROSPECTS = 20
TARGET_CONTACTED = 10


def load(path: Path) -> list[dict[str, str]]:
    with path.open(newline="", encoding="utf-8") as handle:
        reader = csv.DictReader(handle)
        if reader.fieldnames != COLUMNS:
            raise SystemExit(f"FAIL: header does not match the pipeline schema\n  expected: {','.join(COLUMNS)}\n  found:    {','.join(reader.fieldnames or [])}")
        return [row for row in reader]


def problems_for(row: dict[str, str], line: int) -> list[str]:
    problems: list[str] = []
    name = row["business_name"].strip()
    if not name:
        problems.append(f"line {line}: business_name is empty")
    for field, minimum in (("sector", 2), ("contact_route", 3), ("source", 2)):
        if len(row[field].strip()) < minimum:
            problems.append(f"line {line}: {field} is missing")
    if len(row["evidence"].strip()) < MIN_EVIDENCE:
        problems.append(f"line {line}: evidence must describe an observable problem (>= {MIN_EVIDENCE} chars)")
    if row["stage"].strip() not in STAGES:
        problems.append(f"line {line}: stage '{row['stage']}' is not one of {STAGES}")
    total = 0
    for field in SCORE_COLUMNS:
        raw = row[field].strip()
        if raw not in {"0", "1", "2"}:
            problems.append(f"line {line}: {field} must be 0, 1 or 2 (found '{raw}')")
            continue
        total += int(raw)
    try:
        declared = int(row["score_total"])
    except ValueError:
        declared = -1
    if declared != total:
        problems.append(f"line {line}: score_total {row['score_total']} does not match the criteria sum {total}")
    stage = row["stage"].strip()
    if stage in CONTACTED_STAGES and total < MIN_SCORE:
        problems.append(f"line {line}: stage {stage} requires a score of at least {MIN_SCORE} (has {total})")
    if row["next_action_due"].strip():
        try:
            dt.date.fromisoformat(row["next_action_due"].strip())
        except ValueError:
            problems.append(f"line {line}: next_action_due must be YYYY-MM-DD")
    return problems


def report(rows: list[dict[str, str]], today: dt.date) -> str:
    live = [r for r in rows if r["stage"].strip() != "Lost"]
    scored = [(r, int(r["score_total"])) for r in live]
    qualified = [r for r, s in scored if s >= MIN_SCORE]
    contacted = [r for r in live if r["stage"].strip() in CONTACTED_STAGES]
    overdue = []
    for row in live:
        due = row["next_action_due"].strip()
        if not due:
            continue
        try:
            if dt.date.fromisoformat(due) < today:
                overdue.append(row)
        except ValueError:
            overdue.append(row)

    lines = [
        f"Prospect pipeline — {today.isoformat()}",
        "",
        f"  prospects          {len(live):>3} / {TARGET_PROSPECTS}",
        f"  scored {MIN_SCORE}+       {len(qualified):>3}",
        f"  contacted          {len(contacted):>3} / {TARGET_CONTACTED}",
        f"  overdue next steps {len(overdue):>3}",
        "",
        "By stage:",
    ]
    for stage in STAGES:
        count = sum(1 for r in live if r["stage"].strip() == stage)
        if count:
            lines.append(f"  {stage:<14}{count:>3}")
    if overdue:
        lines += ["", "Overdue:"]
        for row in overdue:
            lines.append(f"  {row['business_name']} — {row['next_action']} (due {row['next_action_due']})")
    missing = []
    if len(live) < TARGET_PROSPECTS:
        missing.append(f"{TARGET_PROSPECTS - len(live)} more prospects to source")
    if len(qualified) < 12:
        missing.append(f"{12 - len(qualified)} more must score {MIN_SCORE}+")
    if len(contacted) < TARGET_CONTACTED:
        missing.append(f"{TARGET_CONTACTED - len(contacted)} more first touches to send")
    lines += ["", "Outstanding:" if missing else "Definition of done: met."]
    for item in missing:
        lines.append(f"  - {item}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate and report the prospect pipeline")
    parser.add_argument("--file", default=str(DEFAULT_FILE))
    parser.add_argument("--check", action="store_true", help="validate only; exit 1 on any problem")
    args = parser.parse_args()

    path = Path(args.file)
    if not path.exists():
        raise SystemExit(f"FAIL: {path} does not exist")

    rows = load(path)
    problems: list[str] = []
    for index, row in enumerate(rows, start=2):
        problems.extend(problems_for(row, index))

    if problems:
        print("PIPELINE INVALID")
        for problem in problems:
            print(f"  {problem}")
        return 1
    print(f"OK: {len(rows)} prospect(s) valid")

    if not args.check:
        print()
        print(report(rows, dt.date.today()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
