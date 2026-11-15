#!/usr/bin/env python3
"""Regression tests for the migration-location guard.

All cases use disposable temporary directories. They never access a database,
network, production resource, or the repository's real migration tree.
"""
from __future__ import annotations

import contextlib
import importlib.util
import io
import json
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
EXPECTED = "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql"


def _write(path: str, text: str = "-- migration\\n") -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)


def _baseline(path: str, entries: list[str]) -> None:
    with open(path, "w", encoding="utf-8") as fh:
        json.dump({"known_stray_migrations": entries}, fh)


class MigrationLocationGuardTests(unittest.TestCase):
    def test_stray_sql_at_repo_root_is_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "new.sql"))
            self.assertEqual(guard.find_stray_sql(root), ["new.sql"])

    def test_allowed_directories_are_not_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "supabase", "migrations", "20260101000000_x.sql"))
            _write(os.path.join(root, "supabase", "tests", "golden.sql"))
            _write(os.path.join(root, "tests", "database", "47_x.sql"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_non_sql_files_are_ignored(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "README.md"))
            _write(os.path.join(root, "src", "schema.ts"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_dependency_trees_are_skipped(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "node_modules", "pkg", "setup.sql"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_reviewed_baseline_is_pinned_in_code(self):
        self.assertEqual(guard.REVIEWED_BASELINE_STRAYS, (EXPECTED,))

    def test_reviewed_stray_is_reported_but_not_failed(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, EXPECTED))
            baseline = os.path.join(root, "baseline.json")
            _baseline(baseline, [EXPECTED])
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                result = guard.main(["--root", root, "--baseline", baseline])
            self.assertEqual(result, 0)
            self.assertIn("baselined", err.getvalue())

    def test_new_stray_fails_even_when_reviewed_stray_exists(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, EXPECTED))
            _write(os.path.join(root, "new.sql"))
            baseline = os.path.join(root, "baseline.json")
            _baseline(baseline, [EXPECTED])
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_baseline_cannot_whitelist_an_additional_stray(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, EXPECTED))
            _write(os.path.join(root, "extra.sql"))
            baseline = os.path.join(root, "baseline.json")
            _baseline(baseline, [EXPECTED, "extra.sql"])
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                result = guard.main(["--root", root, "--baseline", baseline])
            self.assertEqual(result, 1)
            self.assertIn("code-reviewed allowlist", err.getvalue())

    def test_baseline_cannot_replace_reviewed_path(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, "replacement.sql"))
            baseline = os.path.join(root, "baseline.json")
            _baseline(baseline, ["replacement.sql"])
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_duplicate_baseline_entries_fail(self):
        with tempfile.TemporaryDirectory() as root:
            _write(os.path.join(root, EXPECTED))
            baseline = os.path.join(root, "baseline.json")
            _baseline(baseline, [EXPECTED, EXPECTED])
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_stale_reviewed_baseline_fails(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = os.path.join(root, "baseline.json")
            _baseline(baseline, [EXPECTED])
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_malformed_baseline_fails_closed(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = os.path.join(root, "baseline.json")
            _write(baseline, '{"known_stray_migrations": "not-a-list"}')
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_allowlist_matches_canonical_migration_directory_contract(self):
        self.assertIn(os.path.join("supabase", "migrations"), guard.ALLOWED_DIRS)


if __name__ == "__main__":
    unittest.main(verbosity=2)
