#!/usr/bin/env python3
"""Isolate each accept_invite guard and prove the journey suite detects its loss.

For every guard: neutralise ONLY that guard, run the suite, record which
assertion failed, then restore the original definition. A guard whose removal
does not fail the suite is reported as MASKED, naming the guard that still
catches the case - that is defence-in-depth evidence, not a passing test.

  python3 scripts/verify-invitation-guards.py [--db avenize_journey]
"""
import argparse
import re
import subprocess
import sys

SUITE = "tests/database/45_customer_one_journey.sql"

# (name, pattern to find, replacement, assertion expected to fail)
MUTATIONS = [
    # Combinations: isolate an OUTCOME by disabling every guard that can mask it.
    ("reuse_protection_off", [
        (r"i\.used=false AND ", ""),
        (r"IF EXISTS \(SELECT 1 FROM public\.staff s WHERE s\.user_id=auth\.uid\(\) AND s\.business_id=v_invite\.business_id\) THEN", "IF false THEN"),
        (r"IF NOT FOUND THEN RAISE EXCEPTION 'Invite was already accepted'; END IF;", "IF false THEN NULL; END IF;"),
     ], "a consumed invitation was accepted again"),
    ("auth_and_email_off", [
        (r"IF auth\.uid\(\) IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;", "IF false THEN NULL; END IF;"),
        (r"IF lower\(btrim\(v_invite\.email\)\) IS DISTINCT FROM lower\(btrim\(v_user_email\)\) THEN", "IF false THEN"),
     ], "unauthenticated caller accepted an invitation"),

    ("auth_guard", [(r"IF auth\.uid\(\) IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;", "IF false THEN NULL; END IF;")], "unauthenticated caller accepted an invitation"),
    ("token_length", [(r"length\(btrim\(p_token\)\) < 32", "false")], "a short token was accepted"),
    ("used_filter", [(r"i\.used=false AND ", "")], "a consumed invitation was accepted again"),
    ("expiry", [(r"AND \(i\.expires_at IS NULL OR i\.expires_at>now\(\)\)", "")], "an expired invitation was accepted"),
    ("email_guard", [(r"IF lower\(btrim\(v_invite\.email\)\) IS DISTINCT FROM lower\(btrim\(v_user_email\)\) THEN", "IF false THEN")], "invitation accepted by the wrong email"),
    ("member_guard", [(r"IF EXISTS \(SELECT 1 FROM public\.staff s WHERE s\.user_id=auth\.uid\(\) AND s\.business_id=v_invite\.business_id\) THEN", "IF false THEN")], "an existing member joined the same business twice"),
    ("used_closure", [(r"IF NOT FOUND THEN RAISE EXCEPTION 'Invite was already accepted'; END IF;", "IF false THEN NULL; END IF;")], "a consumed invitation was accepted again"),
]


def psql(db, sql=None, path=None):
    cmd = ["sudo", "-n", "-u", "postgres", "psql", "-q", "-d", db, "-v", "ON_ERROR_STOP=1"]
    cmd += ["-tAc", sql] if sql else ["-f", path]
    return subprocess.run(cmd, capture_output=True, text=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="avenize_journey")
    db = ap.parse_args().db
    if not re.fullmatch(r"avenize_journey(_[a-z0-9]+)?", db):
        sys.exit("REFUSING: not an allowlisted disposable database name")

    original = psql(db, "select pg_get_functiondef(oid) from pg_proc where proname='accept_invite' and pronargs=2").stdout
    if "CREATE OR REPLACE FUNCTION" not in original:
        sys.exit("REFUSING: could not read accept_invite; is the chain applied?")
    open("/tmp/accept_invite_orig.sql", "w").write(original)

    baseline = psql(db, path=SUITE)
    print(f"baseline: suite exit={baseline.returncode} (0 required before mutating)")
    if baseline.returncode != 0:
        sys.exit("baseline is not green; fix that before attributing failures to mutations")

    print(f"\n{'guard':22s} {'expected assertion':46s} verdict")
    print("-" * 92)
    for name, edits, expected in MUTATIONS:
        broken = original
        missing = False
        for pattern, replacement in edits:
            match = re.search(pattern, broken, re.S)
            if not match:
                missing = True
                break
            broken = broken[:match.start()] + replacement + broken[match.end():]
        if missing:
            print(f"{name:22s} {'(pattern not found)':46s} ERROR")
            continue
        open("/tmp/accept_invite_broken.sql", "w").write(broken)
        psql(db, path="/tmp/accept_invite_broken.sql")
        run = psql(db, path=SUITE)
        fails = [l.split("ERROR:  ", 1)[-1].strip() for l in run.stderr.splitlines() if "TEST FAIL" in l]
        observed = fails[-1] if fails else ""
        if observed:
            verdict = "DETECTED" if expected in observed else f"DETECTED (other: {observed[:40]})"
        else:
            verdict = "MASKED (another guard still rejects)"
        print(f"{name:22s} {expected:46s} {verdict}")
        psql(db, path="/tmp/accept_invite_orig.sql")

    final = psql(db, path=SUITE)
    print(f"\nrestored: suite exit={final.returncode} (0 required)")


if __name__ == "__main__":
    main()
