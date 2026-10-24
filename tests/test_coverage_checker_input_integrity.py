#!/usr/bin/env python3
"""The reviewed-set coverage check must inspect the set production applies.

WHY THIS TEST EXISTS (issue #618)
---------------------------------
`scripts/check_reviewed_set_table_coverage.py` is a BLOCKING governance check
(`supabase.reviewed_set.table_coverage`). It defaulted to the UNAPPROVED plan
(`convergence_plan.json`) while production applies
`convergence_plan.approved.json`, and `scripts/governance/checks.py` invokes it
with no `--plan`. If the two files diverged, the gate could validate one set
while production applied another and still report PASS.

Two defects, both covered here:

1. wrong input  — the default read the unapproved file;
2. fail-open    — an empty `reviewed_apply_set` returned exit 0 / "OK", because
   "nothing to check" was treated as "everything passed".

A third, adjacent requirement: the supplied set must be the one AUTHORISED for
the candidate, not merely some JSON that exists. The approved plan pins a
sha256 per migration, so a set whose files drifted on disk is refused.

Every case asserts the EXIT CODE, because the defect was a wrong exit code.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "check_reviewed_set_table_coverage.py"
MIG = ROOT / "supabase" / "migrations"
CONTRACT = ROOT / "supabase" / "contract"
APPROVED = CONTRACT / "convergence_plan.approved.json"
UNAPPROVED = CONTRACT / "convergence_plan.json"

BOOTSTRAP = "zzzb_security_audit_log_bootstrap.sql"

EXIT_OK = 0
EXIT_UNRESOLVED = 1
EXIT_BAD_INPUT = 2
EXIT_PIN_DRIFT = 3


def run(script: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(script), *args],
        capture_output=True, text=True, cwd=script.parent.parent,
    )


class WrongInput(unittest.TestCase):
    """Defect 1: the default must be the set production is authorised to apply.

    Reproduced by building a throwaway tree that mirrors the repository layout
    with DELIBERATELY DIVERGENT plans: the approved set is complete, the
    unapproved set is missing the security_audit_log bootstrap. The script's
    ROOT is derived from its own location, so a copied script reads the copied
    tree — which makes the divergence controllable.
    """

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="coverage-input-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        (self.tmp / "scripts").mkdir()
        (self.tmp / "supabase").mkdir()
        shutil.copy(SCRIPT, self.tmp / "scripts" / SCRIPT.name)
        # migrations are read-only inputs; link rather than copy 400+ files
        (self.tmp / "supabase" / "migrations").symlink_to(MIG)
        contract = self.tmp / "supabase" / "contract"
        contract.mkdir()

        approved = json.loads(APPROVED.read_text())
        self.assertIn(BOOTSTRAP, approved["reviewed_apply_set"])
        divergent = json.loads(json.dumps(approved))
        divergent["reviewed_apply_set"] = [
            f for f in divergent["reviewed_apply_set"] if f != BOOTSTRAP
        ]
        self.assertNotEqual(
            approved["reviewed_apply_set"], divergent["reviewed_apply_set"],
            "the fixture must actually diverge",
        )
        (contract / "convergence_plan.approved.json").write_text(
            json.dumps(approved))
        (contract / "convergence_plan.json").write_text(json.dumps(divergent))
        self.script = self.tmp / "scripts" / SCRIPT.name

    def test_default_reads_the_approved_set(self):
        """The gate must pass on the approved set, not fail on the other one.

        Before the fix this returned 1: the default read the divergent
        unapproved set and reported the bootstrap as an unresolved read.
        """
        r = run(self.script)
        self.assertEqual(
            r.returncode, EXIT_OK,
            "the default must inspect the APPROVED set (issue #618):\n"
            + r.stdout + r.stderr,
        )
        self.assertIn("30 migrations", r.stdout,
                      "must have inspected the 30-migration approved set")

    def test_explicit_unapproved_set_still_reports_the_defect(self):
        """The check itself must still work — the fix must not blunt it."""
        r = run(self.script, "--plan", str(self.tmp / "supabase" / "contract"
                                           / "convergence_plan.json"))
        self.assertEqual(r.returncode, EXIT_UNRESOLVED, r.stdout + r.stderr)
        self.assertIn("security_audit_log", r.stdout)


class FailClosedInput(unittest.TestCase):
    """Defect 2: nothing to check is not everything passed."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="coverage-failclosed-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)

    def plan(self, name: str, body: str) -> Path:
        p = self.tmp / name
        p.write_text(body)
        return p

    def test_empty_reviewed_set_is_refused(self):
        """Was exit 0 / 'OK'. An empty set is indistinguishable from a plan
        that failed to build, so it must be refused."""
        p = self.plan("empty.json", json.dumps({"reviewed_apply_set": []}))
        r = run(SCRIPT, "--plan", str(p))
        self.assertEqual(r.returncode, EXIT_BAD_INPUT,
                         "an empty set must be refused, not reported OK:\n"
                         + r.stdout + r.stderr)
        self.assertIn("EMPTY", r.stdout)

    def test_missing_file_is_refused_with_a_message(self):
        r = run(SCRIPT, "--plan", str(self.tmp / "nope.json"))
        self.assertEqual(r.returncode, EXIT_BAD_INPUT, r.stdout + r.stderr)
        self.assertIn("REFUSED", r.stdout)
        self.assertNotIn("Traceback", r.stderr,
                         "must refuse deliberately, not raise")

    def test_malformed_json_is_refused(self):
        p = self.plan("bad.json", "{not json")
        r = run(SCRIPT, "--plan", str(p))
        self.assertEqual(r.returncode, EXIT_BAD_INPUT, r.stdout + r.stderr)
        self.assertNotIn("Traceback", r.stderr)

    def test_missing_reviewed_apply_set_key_is_refused(self):
        """Was an unhandled KeyError traceback."""
        p = self.plan("nokey.json", json.dumps({"summary": {}}))
        r = run(SCRIPT, "--plan", str(p))
        self.assertEqual(r.returncode, EXIT_BAD_INPUT, r.stdout + r.stderr)
        self.assertNotIn("Traceback", r.stderr)

    def test_non_object_and_non_list_shapes_are_refused(self):
        for name, body in (("list.json", "[1,2,3]"),
                           ("strset.json", json.dumps({"reviewed_apply_set": "x"}))):
            with self.subTest(name=name):
                r = run(SCRIPT, "--plan", str(self.plan(name, body)))
                self.assertEqual(r.returncode, EXIT_BAD_INPUT, r.stdout + r.stderr)
                self.assertNotIn("Traceback", r.stderr)


class AuthorisationBinding(unittest.TestCase):
    """The set must be the one authorised for the candidate, not just any JSON."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="coverage-pins-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)

    def test_sha256_drift_is_refused(self):
        data = json.loads(APPROVED.read_text())
        target = data["reviewed_apply_set"][0]
        data["migration_sha256"][target] = "0" * 64
        p = self.tmp / "drifted.json"
        p.write_text(json.dumps(data))
        r = run(SCRIPT, "--plan", str(p))
        self.assertEqual(r.returncode, EXIT_PIN_DRIFT,
                         "a set whose files drifted must be refused:\n"
                         + r.stdout + r.stderr)
        self.assertIn("sha256 differs", r.stdout)

    def test_absent_migration_is_refused(self):
        data = json.loads(APPROVED.read_text())
        data["reviewed_apply_set"] = data["reviewed_apply_set"] + [
            "20990101000000_does_not_exist.sql"]
        p = self.tmp / "absent.json"
        p.write_text(json.dumps(data))
        r = run(SCRIPT, "--plan", str(p))
        self.assertEqual(r.returncode, EXIT_PIN_DRIFT, r.stdout + r.stderr)
        self.assertIn("missing from", r.stdout)

    def test_approved_set_on_disk_satisfies_its_own_pins(self):
        """The real approved plan must pass — the pins are not stale."""
        r = run(SCRIPT)
        self.assertEqual(r.returncode, EXIT_OK, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
