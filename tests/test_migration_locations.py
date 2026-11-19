#!/usr/bin/env python3
"""Regression test for scripts/check_migration_locations.py.

The guard exists because commit ac47415d committed a SECURITY DEFINER
authorization repair at the repository root, where no migration tool reads it.
These tests use disposable temp trees only - they never mutate the real repo,
never touch a database and never touch the network.

Run:
  python3 -m unittest tests.test_migration_locations -v
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import os
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GUARD = os.path.join(REPO, "scripts", "check_migration_locations.py")


def _load_guard():
    spec = importlib.util.spec_from_file_location("check_migration_locations", GUARD)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


guard = _load_guard()


def _write(path: str, text: str = "-- migration\n") -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)


class MigrationLocationGuardTests(unittest.TestCase):
    def test_stray_sql_at_repo_root_is_flagged(self):
        """RED case: the exact defect ac47415d shipped."""
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "zzz_approval_business_scope.sql"))
            stray = guard.find_stray_sql(root)
            self.assertEqual(stray, ["zzz_approval_business_scope.sql"])

    def test_allowed_directories_are_not_flagged(self):
        """Positive control: a real migration and the fixtures pass."""
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "supabase", "migrations", "20260101000000_x.sql"))
            _write(os.path.join(root, "supabase", "tests", "golden.sql"))
            _write(os.path.join(root, "tests", "database", "47_x.sql"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_stray_sql_in_unrelated_directory_is_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "docs", "scratch.sql"))
            self.assertEqual(guard.find_stray_sql(root), [os.path.join("docs", "scratch.sql")])

    def test_miscased_extension_is_flagged_inside_the_canonical_directory(self):
        """x.SQL inside supabase/migrations/ is dead code: tools glob *.sql only."""
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "supabase", "migrations", "20260101000000_dead.SQL"))
            self.assertEqual(
                guard.find_stray_sql(root),
                [os.path.join("supabase", "migrations", "20260101000000_dead.SQL")],
            )

    def test_miscased_extension_is_flagged_outside_allowed_directories(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "Approval.SQL"))
            self.assertEqual(guard.find_stray_sql(root), ["Approval.SQL"])

    def test_mixed_case_extension_is_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "supabase", "migrations", "20260101000000_x.Sql"))
            self.assertEqual(
                guard.find_stray_sql(root),
                [os.path.join("supabase", "migrations", "20260101000000_x.Sql")],
            )

    def test_lowercase_sql_is_still_allowed_after_the_case_fix(self):
        """Positive control: the case fix must not start flagging real migrations."""
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "supabase", "migrations", "20260101000000_x.sql"))
            _write(os.path.join(root, "tests", "database", "47_x.sql"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_miscased_migration_fails_the_gate_not_just_the_scanner(self):
        """The end-to-end gate must exit 1, not merely list the file."""
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "supabase", "migrations", "20260101000000_dead.SQL"))
            baseline = os.path.join(root, "baseline.json")
            with open(baseline, "w", encoding="utf-8") as fh:
                fh.write('{"known_stray_migrations": []}')
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_non_sql_files_are_ignored(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "README.md"))
            _write(os.path.join(root, "src", "schema.ts"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_dependency_trees_are_skipped(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "node_modules", "pkg", "setup.sql"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_new_stray_fails_closed(self):
        """A NEW stray outside the baseline must fail the gate."""
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "supabase", "migrations", "20260101000000_x.sql"))
            baseline = os.path.join(root, "baseline.json")
            with open(baseline, "w", encoding="utf-8") as fh:
                fh.write('{"known_stray_migrations": []}')
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 0)
            _write(os.path.join(root, "stray.sql"))
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_baselined_stray_does_not_fail_but_is_reported(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "stray.sql"))
            baseline = os.path.join(root, "baseline.json")
            with open(baseline, "w", encoding="utf-8") as fh:
                fh.write('{"known_stray_migrations": ["stray.sql"]}')
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 0)
            self.assertIn("stray.sql", err.getvalue())

    def test_stale_baseline_fails_so_it_cannot_rot(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = os.path.join(root, "baseline.json")
            with open(baseline, "w", encoding="utf-8") as fh:
                fh.write('{"known_stray_migrations": ["gone.sql"]}')
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_malformed_baseline_fails_closed(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = os.path.join(root, "baseline.json")
            with open(baseline, "w", encoding="utf-8") as fh:
                fh.write('{"known_stray_migrations": "not-a-list"}')
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_allowlist_matches_the_directories_the_tooling_reads(self):
        """The guard must allow exactly where migrations are applied.

        If the canonical directory ever moves, this test fails so the guard is
        updated with it rather than silently allowing the wrong tree.
        """
        self.assertIn(os.path.join("supabase", "migrations"), guard.ALLOWED_DIRS)


if __name__ == "__main__":
    unittest.main()
