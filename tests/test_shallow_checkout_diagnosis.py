"""A shallow checkout must not be reported as stale evidence.

THE DEFECT THIS PINS
--------------------
Issue #614 binds the convergence plan to the commit the live probe ran against:
`assert_candidate_in_history` refuses (exit 13) when that commit is not an
ancestor of HEAD. The refusal is correct and must stay fail-closed.

What it got wrong is the diagnosis. Closure criterion 6 asks a *second clean
checkout* to re-derive the plan from the committed artifact. The most common
clean checkout is depth-limited - `git clone --depth 1`, which is what the
automation charter and most CI checkouts do - and a depth-limited clone cannot
resolve a commit that sits behind HEAD. In that situation the gate refused with
"not in this repository's history. Re-probe the candidate before approving",
which:

  * accuses the evidence when the evidence is fine, and
  * prescribes re-running a live production probe for a checkout problem.

The repository already treats that misattribution as a defect in its own right
(`tests/test_convergence_provenance_ci_history.py`: "The gate would go red for a
wiring reason while reporting a provenance reason, which is worse than no gate:
the exit code accuses the evidence"). The CI side was fixed with `fetch-depth: 0`;
this pins the diagnosis a local reviewer sees.

WHY THIS IS NOT A REASON TO WEAKEN THE GATE
-------------------------------------------
Both paths still exit nonzero, so a shallow checkout still cannot approve
anything. Only the message changes, plus the positive control proving that a
genuinely absent commit in a *complete* checkout still gets the staleness
diagnosis. The controls use real `git init` / `git clone --depth 1` on a
disposable fixture repository - no mocks, no network, no database.
"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# Runs in a child interpreter so REPO_ROOT (read at import time) can point at the
# fixture clone instead of this repository.
PROBE = """
import json, sys
sys.path.insert(0, {scripts!r})
from provenance_artifacts import ProvenanceError, assert_candidate_in_history

try:
    assert_candidate_in_history({{"candidate_sha": {candidate!r}}})
except ProvenanceError as exc:
    print(json.dumps({{"code": exc.code, "message": str(exc)}}))
    sys.exit(0)
print(json.dumps({{"code": 0, "message": "accepted"}}))
"""


def _git(cwd, *args):
    return subprocess.run(
        ["git", *args], cwd=cwd, capture_output=True, text=True, check=True
    ).stdout.strip()


def _fixture_repo(base: Path) -> tuple[Path, str, str]:
    """A real repository with two commits, a depth-1 clone of its tip, and a full clone."""
    origin = base / "origin"
    origin.mkdir()
    _git(origin, "init", "-q", "-b", "main")
    _git(origin, "config", "user.email", "test@example.invalid")
    _git(origin, "config", "user.name", "test")
    (origin / "file.txt").write_text("one\n")
    _git(origin, "add", "file.txt")
    _git(origin, "commit", "-q", "-m", "first")
    first = _git(origin, "rev-parse", "HEAD")
    (origin / "file.txt").write_text("two\n")
    _git(origin, "commit", "-q", "-am", "second")
    tip = _git(origin, "rev-parse", "HEAD")

    shallow = base / "shallow"
    # --no-local forces the transport that honours --depth; a plain local clone
    # would copy the whole history and prove nothing.
    _git(base, "clone", "-q", "--depth", "1", "--no-local", f"file://{origin}", str(shallow))
    full = base / "full"
    _git(base, "clone", "-q", "--no-local", f"file://{origin}", str(full))
    return shallow, first, tip, full


def _diagnose(repo: Path, candidate: str) -> dict:
    proc = subprocess.run(
        [sys.executable, "-c", PROBE.format(scripts=str(ROOT / "scripts"), candidate=candidate)],
        capture_output=True,
        text=True,
        env={"REPO_ROOT": str(repo), "PATH": "/usr/bin:/bin:/usr/local/bin", "HOME": str(repo)},
    )
    assert proc.returncode == 0, proc.stderr
    return json.loads(proc.stdout)


class ShallowCheckoutDiagnosis(unittest.TestCase):
    def test_shallow_clone_names_the_checkout_not_the_evidence(self):
        with tempfile.TemporaryDirectory() as td:
            shallow, first, _tip, _full = _fixture_repo(Path(td))
            result = _diagnose(shallow, first)

        self.assertEqual(result["code"], 13, "the gate must still refuse")
        message = result["message"]
        self.assertIn("shallow", message)
        self.assertIn("--unshallow", message)
        self.assertNotIn(
            "Re-probe the candidate",
            message,
            "a depth-limited checkout must not prescribe a new live probe",
        )

    def test_commit_present_in_the_shallow_clone_is_accepted(self):
        with tempfile.TemporaryDirectory() as td:
            shallow, _first, tip, _full = _fixture_repo(Path(td))
            result = _diagnose(shallow, tip)

        self.assertEqual(result["code"], 0, result["message"])

    def test_absent_commit_in_a_complete_checkout_still_reports_staleness(self):
        with tempfile.TemporaryDirectory() as td:
            _shallow, _first, _tip, full = _fixture_repo(Path(td))
            result = _diagnose(full, "0" * 40)

        self.assertEqual(result["code"], 13)
        message = result["message"]
        self.assertIn("not in this repository's history", message)
        self.assertNotIn("shallow", message, "a complete checkout has no shallow excuse")


if __name__ == "__main__":
    unittest.main()
