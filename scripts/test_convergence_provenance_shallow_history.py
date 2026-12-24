#!/usr/bin/env python3
"""Git-fixture regression control for the shallow-checkout provenance gap (#689).

`test_convergence_provenance_controls.py` builds its fixtures by copying tracked
files into a temporary directory with no `.git`, so it cannot exercise candidate
ancestry at all. Its control 4 fabricates `candidate_sha = "0" * 40` instead of
testing a real repository history, which is why the whole suite stays green while
a shallow checkout refuses.

`verify_convergence_reproducible.py` promises to "run from any checkout", and the
automation charter's SETUP mandates `git clone --depth 1`. This control builds
exactly that checkout and asserts six things:

  A. the fixture really is a shallow clone;
  B. the read-only verifier reproduces the committed plan without accusing the
     evidence for missing local history;
  C. approval still fails closed on the same checkout;
  D. the older-artifact override requires an explicit external scratch output;
  E. the override refuses output paths inside the repository;
  F. the override is unavailable without JSON-only output.

Control B fails on the current tree: the verifier exits 13 with
"REFUSED (provenance): probe artifact names commit ..., which is not in this
repository's history." That is issue #689. The exit code accuses the evidence for
a missing-history environment problem.

Exit codes: 0 all controls pass; 1 a control failed; 3 the fixture could not be
built (shallow source, missing git) -- BLOCKED, never reported as a pass.

Local git plumbing only: no network, no credentials, no database.

    python3 scripts/test_convergence_provenance_shallow_history.py
    python3 scripts/test_convergence_provenance_shallow_history.py --source /path/to/full/history/checkout
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TIMEOUT = 300

EXIT_PASS = 0
EXIT_FAIL = 1
EXIT_BLOCKED = 3

PASS = 0
FAIL = 0


def _report(label: str, ok: bool, detail: str = "") -> None:
    global PASS, FAIL
    if ok:
        PASS += 1
        print(f"ok    {label}")
    else:
        FAIL += 1
        print(f"FAIL  {label}: {detail}")


def _git(*args: str, cwd: Path) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["git", *args], cwd=cwd, capture_output=True, text=True, timeout=TIMEOUT
    )


def _run(
    cmd: list[str],
    cwd: Path,
    env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess:
    return subprocess.run(
        cmd,
        cwd=cwd,
        capture_output=True,
        text=True,
        timeout=TIMEOUT,
        env=env,
    )


def _build_shallow_fixture(source: Path, dest: Path) -> subprocess.CompletedProcess:
    # file:// + --no-local forces a real fetch instead of local hardlinks, so the
    # depth limit is applied the same way a remote clone would apply it.
    url = source.resolve().as_uri()
    return _git("clone", "--depth", "1", "--no-local", url, str(dest), cwd=dest.parent)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source",
        type=Path,
        default=ROOT,
        help="full-history checkout to clone the shallow fixture from (default: this tree)",
    )
    args = parser.parse_args()

    if shutil.which("git") is None:
        print("BLOCKED: git is not installed; the ancestry fixture cannot be built")
        return EXIT_BLOCKED

    source = args.source.resolve()
    probe = _git("rev-parse", "--git-dir", cwd=source)
    if probe.returncode != 0:
        print(f"BLOCKED: {source} is not a git checkout; the ancestry fixture cannot be built")
        return EXIT_BLOCKED
    shallow = _git("rev-parse", "--is-shallow-repository", cwd=source)
    if shallow.stdout.strip() == "true":
        print(
            f"BLOCKED: {source} is itself a shallow clone, so a shallow fixture of it "
            "would prove nothing. Re-run with --source pointing at a full-history "
            "checkout (git fetch --unshallow)."
        )
        return EXIT_BLOCKED

    with tempfile.TemporaryDirectory(prefix="conv-shallow-") as tmp:
        fixture = Path(tmp) / "fixture"
        clone = _build_shallow_fixture(source, fixture)
        if clone.returncode != 0:
            print(f"BLOCKED: could not build the shallow fixture: {clone.stderr.strip()[:300]}")
            return EXIT_BLOCKED

        depth = _git("rev-list", "--count", "HEAD", cwd=fixture)
        is_shallow = _git("rev-parse", "--is-shallow-repository", cwd=fixture)
        _report(
            "control A: fixture is a depth-1 shallow clone",
            is_shallow.stdout.strip() == "true" and depth.stdout.strip() == "1",
            f"is_shallow={is_shallow.stdout.strip()!r} commits={depth.stdout.strip()!r}",
        )

        verifier = _run([sys.executable, "scripts/verify_convergence_reproducible.py"], cwd=fixture)
        verifier_out = f"{verifier.stdout}\n{verifier.stderr}"
        ran_chain = "artifact self-hash OK" in verifier_out
        accuses_evidence = "REFUSED (provenance)" in verifier_out
        _report(
            "control B: shallow checkout does not misreport a provenance failure",
            verifier.returncode == 0 and ran_chain and not accuses_evidence,
            f"rc={verifier.returncode} ran_chain={ran_chain} "
            f"output={verifier_out.strip()[-300:]!r}",
        )

        approval = _run([sys.executable, "scripts/approve_convergence_plan.py", "--check"], cwd=fixture)
        _report(
            "control C: approval still fails closed on the same shallow checkout",
            approval.returncode != 0 and "REFUSED (provenance)" in approval.stderr,
            f"rc={approval.returncode} stderr={approval.stderr.strip()[:200]!r}",
        )

        # The older-artifact override is a verifier-only replay facility. It must
        # never be usable with the planner's default reviewed-plan output path.
        unscoped_env = dict(os.environ)
        unscoped_env.pop("CONV_OUT", None)
        unscoped = _run(
            [
                sys.executable,
                "scripts/plan_migration_convergence.py",
                "--json",
                "--allow-older-artifact",
            ],
            cwd=fixture,
            env=unscoped_env,
        )
        _report(
            "control D: older-artifact mode requires explicit scratch output",
            unscoped.returncode == 2 and "CONV_OUT" in unscoped.stderr,
            f"rc={unscoped.returncode} stderr={unscoped.stderr.strip()[:200]!r}",
        )

        repo_output = fixture / "supabase" / "contract" / "unsafe-replay.json"
        in_repo = _run(
            [
                sys.executable,
                "scripts/plan_migration_convergence.py",
                "--json",
                "--allow-older-artifact",
            ],
            cwd=fixture,
            env={**os.environ, "CONV_OUT": str(repo_output)},
        )
        _report(
            "control E: older-artifact mode rejects repository output paths",
            in_repo.returncode == 2
            and "outside the repository" in in_repo.stderr
            and not repo_output.exists(),
            f"rc={in_repo.returncode} stderr={in_repo.stderr.strip()[:200]!r}",
        )

        external_output = Path(tempfile.gettempdir()) / "avenize-convergence-replay-guard.json"
        no_json = _run(
            [
                sys.executable,
                "scripts/plan_migration_convergence.py",
                "--allow-older-artifact",
            ],
            cwd=fixture,
            env={**os.environ, "CONV_OUT": str(external_output)},
        )
        _report(
            "control F: older-artifact mode requires JSON-only output",
            no_json.returncode == 2 and "--json" in no_json.stderr,
            f"rc={no_json.returncode} stderr={no_json.stderr.strip()[:200]!r}",
        )

    print(f"\nPASS={PASS} FAIL={FAIL}")
    if FAIL:
        print("RESULT: FAIL - see the failing control above (issue #689)")
        return EXIT_FAIL
    print("RESULT: PASS - shallow checkout handled without accusing the evidence")
    return EXIT_PASS


if __name__ == "__main__":
    sys.exit(main())
