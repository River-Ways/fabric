"""Regression for a missing PostgreSQL client in the migration gate."""
from __future__ import annotations

import importlib.util
import sys
import unittest
from contextlib import redirect_stderr
from io import StringIO
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "check_migration_apply.py"
SPEC = importlib.util.spec_from_file_location("check_migration_apply", SCRIPT)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError("cannot load scripts/check_migration_apply.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class MissingPostgresClientTests(unittest.TestCase):
    def test_missing_psql_is_reported_as_blocked_without_traceback(self) -> None:
        stderr = StringIO()
        with (
            patch.object(sys, "argv", ["check_migration_apply.py"]),
            patch.object(MODULE.subprocess, "run", side_effect=FileNotFoundError("psql")),
            redirect_stderr(stderr),
        ):
            result = MODULE.main()

        self.assertEqual(result, 2)
        self.assertIn("BLOCKED: PostgreSQL client 'psql' is unavailable on PATH", stderr.getvalue())
        self.assertNotIn("Traceback", stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
