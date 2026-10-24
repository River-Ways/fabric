"""The reviewed convergence set must be self-sufficient for what it reads.

WHY THIS TEST EXISTS
--------------------
Production `kgsgqvatyleetyquffya` has `log_security_event` but not the
`security_audit_log` table it writes to. The reviewed set contained
`zzzc_my_security_events.sql`, whose SQL-language body reads that table.
Postgres validates a SQL-language body at CREATE time, so applying the set to a
production-shaped database aborted:

    ERROR: relation "public.security_audit_log" does not exist

Measured on postgres:17 (production reports 17.6) with the production shape:
28 applied / 1 failed without the bootstrap; 30/30 with it.

The existing gates missed it for a structural reason worth remembering:
`check_convergence_order_dependencies.py` compares COLUMN dependencies within
the set and never asks whether a table exists at all, while
`verify_production_contract.py` compares the contract manifest, which is built
from FRONTEND references — a backend-only table no frontend query names is not
in it. A table that is neither a column dependency nor a contract object fell
between the two gates, yet its absence stopped the apply.
"""
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIG = ROOT / "supabase" / "migrations"
# The APPROVED plan is the set production is authorised to apply, so the
# assertions below must be made against it. Reading the unapproved sibling was
# the same wrong-input defect fixed in the coverage checker (issue #618).
PLAN = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"

BOOTSTRAP = "zzzb_security_audit_log_bootstrap.sql"
DEPENDENT = "zzzc_my_security_events.sql"


def strip_comments(sql: str) -> str:
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)
    return re.sub(r"--[^\n]*", "", sql)


def set_files() -> list[str]:
    return json.loads(PLAN.read_text())["reviewed_apply_set"]


class SecurityAuditLogBootstrap(unittest.TestCase):
    def test_bootstrap_is_in_the_reviewed_set(self):
        """The defect, pinned so it cannot silently regress."""
        self.assertIn(
            BOOTSTRAP, set_files(),
            "the security_audit_log bootstrap must be in the reviewed set: "
            f"{DEPENDENT} reads a table production does not have, and a "
            "SQL-language function body is validated at CREATE time",
        )

    def test_bootstrap_precedes_its_dependent(self):
        """Filename order IS dependency order for this chain."""
        ordered = sorted(set_files())
        self.assertIn(BOOTSTRAP, ordered)
        self.assertIn(DEPENDENT, ordered)
        self.assertLess(
            ordered.index(BOOTSTRAP), ordered.index(DEPENDENT),
            "the bootstrap must sort before zzzc_my_security_events.sql",
        )

    def test_bootstrap_creates_and_locks_down_together(self):
        """A table holding pre-auth failed-login addresses must not ship unlocked.

        Migration 998 blanket-grants SELECT/INSERT/UPDATE/DELETE to
        authenticated, so a freshly created table is client-readable unless the
        REVOKE ships with it. Creating without revoking is a regression.
        """
        sql = strip_comments((MIG / BOOTSTRAP).read_text())
        self.assertRegex(
            sql, r"(?i)create\s+table\s+if\s+not\s+exists\s+public\.security_audit_log")
        self.assertRegex(sql, r"(?i)enable\s+row\s+level\s+security")
        self.assertRegex(
            sql,
            r"(?i)revoke\s+all\s+on\s+public\.security_audit_log\s+from\s+anon\s*,\s*authenticated",
        )
        # No client policy may be added: a pre-auth event cannot be scoped to an
        # owner who is not yet known.
        self.assertNotRegex(sql, r"(?i)create\s+policy")

    def test_bootstrap_is_idempotent(self):
        """Re-applying must not fail — the chain is applied by hand."""
        sql = (MIG / BOOTSTRAP).read_text()
        self.assertNotRegex(sql, r"(?i)create\s+table\s+(?!if\s+not\s+exists)")
        self.assertNotRegex(sql, r"(?i)create\s+index\s+(?!if\s+not\s+exists)")
        self.assertNotRegex(sql, r"(?i)add\s+column\s+(?!if\s+not\s+exists)")

    def test_bootstrap_matches_the_shape_the_writers_use(self):
        """`log_security_event` inserts 8 named columns; the table must have them."""
        boot = strip_comments((MIG / BOOTSTRAP).read_text()).lower()
        writer = strip_comments((MIG / "zzz_auth_protocol_repair.sql").read_text())
        ins = re.search(
            r"insert\s+into\s+public\.security_audit_log\s*\(([^)]*)\)", writer, re.I)
        self.assertIsNotNone(ins, "expected the writer to name its columns")
        cols = [c.strip().lower() for c in ins.group(1).split(",")]
        for c in cols:
            self.assertRegex(
                boot, rf"\b{re.escape(c)}\b",
                f"the bootstrap must define column '{c}' that the writer inserts",
            )


class CoverageCheckIsWired(unittest.TestCase):
    def test_coverage_script_exists_and_passes(self):
        script = ROOT / "scripts" / "check_reviewed_set_table_coverage.py"
        self.assertTrue(script.exists(), "the coverage check must exist")
        r = subprocess.run([sys.executable, str(script)],
                           capture_output=True, text=True, cwd=ROOT)
        self.assertEqual(
            r.returncode, 0,
            "the coverage check must pass on the reviewed set:\n"
            + r.stdout + r.stderr,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
