"""Regression: the production convergence plan must restore safe pre-auth audit writes.

Runs without production credentials, DB access, or mutations. The test covers the
gap where creating security_audit_log alone still leaves the live writer
unavailable to anonymous failed-login requests.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "scripts"
MIGRATIONS = ROOT / "supabase" / "migrations"
sys.path.insert(0, str(SCRIPTS))
sys.path.insert(0, str(ROOT / "tests"))
from validate_convergence_plan import SECURITY_REPAIR_MIGRATIONS  # noqa: E402
from _provenance_fixture import build_bound_approval  # noqa: E402

BOOTSTRAP = "zzzb_security_audit_log_bootstrap.sql"
READER = "zzzc_my_security_events.sql"
HARDENED_WRITER = "zzzzzzzzzzzzzzzzzzzzzzzzzzzz_security_audit_integrity.sql"


class SecurityAuditWriterCoverage(unittest.TestCase):
    def test_storage_reader_and_safe_anon_writer_required(self):
        for name in (BOOTSTRAP, HARDENED_WRITER):
            self.assertIn(name, SECURITY_REPAIR_MIGRATIONS)
        self.assertLess(BOOTSTRAP, READER)
        self.assertLess(READER, HARDENED_WRITER)

    def test_hardening_grants_anon_only_to_guarded_writer(self):
        sql = (MIGRATIONS / HARDENED_WRITER).read_text()
        self.assertIn("CREATE OR REPLACE FUNCTION public.log_security_event", sql)
        self.assertIn("v_event_type <> 'login_failed'", sql)
        self.assertIn("p_success IS DISTINCT FROM FALSE", sql)
        self.assertIn("p_user_id IS NOT NULL", sql)
        self.assertIn("p_business_id IS NOT NULL", sql)
        self.assertIn("sanitize_security_audit_metadata", sql)
        self.assertIn("GRANT EXECUTE ON FUNCTION public.log_security_event", sql)
        self.assertIn("TO anon, authenticated, service_role", sql)
        self.assertIn("REVOKE ALL ON FUNCTION public.log_security_event", sql)

    def _validate(self, include_writer: bool):
        files = sorted(set(SECURITY_REPAIR_MIGRATIONS) | {READER})
        if not include_writer:
            files.remove(HARDENED_WRITER)
        sha256 = {f: hashlib.sha256((MIGRATIONS / f).read_bytes()).hexdigest()
                  for f in files}
        with tempfile.TemporaryDirectory() as temp:
            temp = Path(temp)
            plan = temp / "plan.json"
            approved = temp / "approved.json"
            plan.write_text(json.dumps({"reviewed_apply_set": files}))
            # Approval is bound to the evidence that produced the set (issue
            # #614), so the fixture supplies a genuinely bound artifact rather
            # than an unbound record the validator would now refuse.
            approval, bound_env = build_bound_approval(temp, files)
            approved.write_text(json.dumps(approval))
            env = os.environ.copy()
            env.update(bound_env)
            env.update({
                "REPO_ROOT": str(ROOT),
                "PLAN_FILE": str(plan),
                "APPROVED_FILE": str(approved),
            })
            return subprocess.run(
                [sys.executable, str(SCRIPTS / "validate_convergence_plan.py"),
                 "--quiet"],
                env=env, cwd=ROOT, text=True, capture_output=True, timeout=20,
            )

    def test_hash_valid_plan_without_hardened_writer_fails_closed(self):
        result = self._validate(False)
        self.assertEqual(result.returncode, 11, result.stderr)
        self.assertIn(HARDENED_WRITER, result.stderr)

    def test_hash_valid_plan_with_hardened_writer_passes(self):
        result = self._validate(True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_apply_runner_checks_dependencies_and_retains_diagnostics(self):
        runner = (SCRIPTS / "apply_convergence_plan.sh").read_text()
        self.assertIn("python3 scripts/check_reviewed_set_table_coverage.py", runner)
        self.assertIn('python3 -c "$(cat', runner)
        self.assertNotIn("python3 - <<'PY'", runner.split("sanitize() {", 1)[1])


if __name__ == "__main__":
    unittest.main()
