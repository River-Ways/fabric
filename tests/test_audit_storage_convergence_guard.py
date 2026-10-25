"""Fail-closed regression tests for the backend-only security audit sink.

No production connection, credentials, writes or database fixture required.
These tests prove that an otherwise hash-valid apply set cannot omit the sink
that the SQL-language my_security_events() function must read at CREATE time.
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
sys.path.insert(0, str(SCRIPTS))
from validate_convergence_plan import SECURITY_REPAIR_MIGRATIONS  # noqa: E402

AUDIT_MIGRATION = "20261023120000_security_audit_storage_closure.sql"
READER_MIGRATION = "zzzc_my_security_events.sql"


class AuditStorageConvergenceGuard(unittest.TestCase):
    def test_storage_bootstrap_is_required_before_reader(self) -> None:
        self.assertIn(AUDIT_MIGRATION, SECURITY_REPAIR_MIGRATIONS)
        self.assertLess(AUDIT_MIGRATION, READER_MIGRATION)
        sql = (ROOT / "supabase" / "migrations" / AUDIT_MIGRATION).read_text()
        self.assertIn("CREATE TABLE IF NOT EXISTS public.security_audit_log", sql)
        self.assertIn("ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY", sql)
        self.assertIn("REVOKE ALL ON TABLE public.security_audit_log FROM PUBLIC, anon, authenticated", sql)
        self.assertIn("CREATE INDEX IF NOT EXISTS idx_security_audit_created", sql)
        self.assertNotIn("DROP TABLE", sql.upper())
        self.assertNotIn("TRUNCATE", sql.upper())

    def _validate(self, include_storage: bool) -> subprocess.CompletedProcess[str]:
        ordered = sorted({*SECURITY_REPAIR_MIGRATIONS, READER_MIGRATION})
        if not include_storage:
            ordered.remove(AUDIT_MIGRATION)
        migrations = ROOT / "supabase" / "migrations"
        digests = {
            name: hashlib.sha256((migrations / name).read_bytes()).hexdigest()
            for name in ordered
        }
        with tempfile.TemporaryDirectory() as directory:
            plan = Path(directory) / "plan.json"
            approved = Path(directory) / "approved.json"
            plan.write_text(json.dumps({"reviewed_apply_set": ordered}))
            approved.write_text(json.dumps({
                "reviewed_apply_set": ordered,
                "migration_sha256": digests,
            }))
            env = dict(os.environ)
            env.update({
                "REPO_ROOT": str(ROOT),
                "PLAN_FILE": str(plan),
                "APPROVED_FILE": str(approved),
            })
            return subprocess.run(
                [sys.executable, str(SCRIPTS / "validate_convergence_plan.py"), "--quiet"],
                cwd=ROOT,
                env=env,
                text=True,
                capture_output=True,
                timeout=20,
            )

    def test_hash_valid_plan_without_storage_fails_closed(self) -> None:
        result = self._validate(include_storage=False)
        self.assertEqual(result.returncode, 11, result.stderr)
        self.assertIn(AUDIT_MIGRATION, result.stderr)

    def test_hash_valid_plan_with_storage_passes(self) -> None:
        result = self._validate(include_storage=True)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
