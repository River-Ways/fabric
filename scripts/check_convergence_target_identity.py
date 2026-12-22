#!/usr/bin/env python3
"""check_convergence_target_identity.py — refuse to apply to the wrong database.

The apply path is already fail-closed about *what* it applies: the reviewed set is
sha256-pinned, the ordering is checked, the table coverage is enforced, and a
backup acknowledgement is required. It was NOT fail-closed about *where* it
applies. A correct, fully-approved set pointed at the wrong project is still a
production incident — and nothing in the chain noticed.

The approved snapshot already records `project_ref` (the project the probe read).
This check binds the database the operator is about to write to, to that ref.

It resolves identity from `SUPABASE_DB_URL` WITHOUT connecting, so it runs before
any credential is used:

  * direct      host `db.<ref>.supabase.co`      -> ref is in the host
  * pooler      host `<region>.pooler.supabase.com`, user `postgres.<ref>`
                                                  -> ref is the user's suffix
  * self-hosted any other host                    -> ref cannot be inferred, so
                                                     it FAILS CLOSED unless an
                                                     explicit `--expect-ref` is
                                                     supplied

A URL whose host matches no known shape is not "probably fine". Unknown identity
is the failure mode this exists to catch.

Exit codes:
    0   target identity matches the approved project ref
    2   SUPABASE_DB_URL is not set
    4   identity mismatch (wrong project)
    5   identity could not be determined and no explicit ref was given

The connection URL and password are never printed.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(os.environ.get("REPO_ROOT", str(Path(__file__).resolve().parent.parent))).resolve()
APPROVED = Path(
    os.environ.get("APPROVED_FILE", str(ROOT / "supabase" / "contract" / "convergence_plan.approved.json"))
)

EXIT_OK = 0
EXIT_NO_URL = 2
EXIT_MISMATCH = 4
EXIT_UNDETERMINED = 5

DIRECT_RE = re.compile(r"^db\.([a-z0-9-]+)\.supabase\.(co|net|in)$", re.I)
POOLER_USER_RE = re.compile(r"^postgres\.([a-z0-9-]+)$", re.I)
POOLER_HOST_RE = re.compile(r"\.pooler\.supabase\.(com|co|net|in)$", re.I)


def approved_project_ref() -> str | None:
    """The project ref the reviewed plan was probed against, if recorded."""
    try:
        doc = json.loads(APPROVED.read_text())
    except Exception:  # noqa: BLE001 - a missing/!json snapshot is handled by the validator
        return None
    ref = doc.get("project_ref")
    return ref if isinstance(ref, str) and ref else None


def resolve_identity(url: str) -> tuple[str | None, str, str]:
    """Return (ref_or_None, host, user). Never raises on a malformed URL."""
    try:
        parts = urlsplit(url)
    except Exception:  # noqa: BLE001
        return None, "", ""
    host = (parts.hostname or "").lower()
    user = ""
    if parts.username:
        user = parts.username.lower()

    m = DIRECT_RE.match(host)
    if m:
        return m.group(1).lower(), host, user

    if POOLER_HOST_RE.search(host):
        mu = POOLER_USER_RE.match(user)
        if mu:
            return mu.group(1).lower(), host, user
        return None, host, user

    return None, host, user


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument(
        "--expect-ref",
        default=None,
        help="explicit project ref to require (overrides the approved snapshot; "
        "required for self-hosted targets whose ref cannot be inferred)",
    )
    args = ap.parse_args()

    url = os.environ.get("SUPABASE_DB_URL", "")
    if not url:
        print("ERROR: SUPABASE_DB_URL is not set; cannot confirm the target identity.", file=sys.stderr)
        return EXIT_NO_URL

    expected = (args.expect_ref or approved_project_ref() or "").lower()
    ref, host, user = resolve_identity(url)

    if not expected:
        print(
            "ERROR: no expected project ref. The approved snapshot records none and "
            "--expect-ref was not given, so the target cannot be confirmed. Refusing.",
            file=sys.stderr,
        )
        return EXIT_UNDETERMINED

    if ref is None:
        # Unknown shape (likely self-hosted). Fail closed: an unconfirmable target
        # is exactly what must not receive an approved-looking migration set.
        print(
            f"ERROR: cannot determine the project ref from the connection target "
            f"(host={host or 'unparsed'}). Refusing to apply to an unconfirmed target. "
            f"Pass --expect-ref=<ref> only after confirming the host yourself.",
            file=sys.stderr,
        )
        return EXIT_UNDETERMINED

    if ref != expected:
        print(
            f"ERROR: target identity mismatch. The approved plan was probed against "
            f"project '{expected}', but SUPABASE_DB_URL points at '{ref}' "
            f"(host={host}). Refusing to apply a set reviewed for a different database.",
            file=sys.stderr,
        )
        return EXIT_MISMATCH

    print(f"target identity confirmed: project '{ref}' matches the approved plan (host={host})")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
