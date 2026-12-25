#!/usr/bin/env python3
"""Regression tests for the fail-closed migration-location guard.

All tests use disposable temporary directories. They do not access a database,
the network, production credentials, or the real repository tree.
"""
from __future__ import annotations

import contextlib
import hashlib
import importlib.util
import io
import json
import os
import tempfile
import unittest
from unittest import mock

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GUARD = os.path.join(REPO, "scripts", "check_migration_locations.py")

spec = importlib.util.spec_from_file_location("check_migration_locations", GUARD)
guard = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(guard)

APPROVED = "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql"

# Captured before any test patches the pin dict.
REVIEWED_PINS = dict(guard.APPROVED_KNOWN_STRAY_SHA256)


def write(path: str, value: str = "-- migration\n") -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(value)


def write_baseline(root: str, entries: list[str] | None = None) -> str:
    path = os.path.join(root, "scripts", "migration_location_baseline.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if entries is None:
        entries = list(guard.APPROVED_KNOWN_STRAY_MIGRATIONS)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump({"known_stray_migrations": entries}, fh)
    return path


class MigrationLocationGuardTests(unittest.TestCase):
    def setUp(self):
        # Fixtures write the pinned path with the default body; pin that body so
        # the content check is exercised without reading the real repository tree.
        self._pin = mock.patch.dict(
            guard.APPROVED_KNOWN_STRAY_SHA256,
            {APPROVED: hashlib.sha256(b"-- migration\n").hexdigest()},
        )
        self._pin.start()
        self.addCleanup(self._pin.stop)

    def test_stray_sql_at_repo_root_is_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "new.sql"))
            self.assertEqual(guard.find_stray_sql(root), ["new.sql"])

    def test_allowed_directories_are_not_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "supabase", "migrations", "20260101000000_x.sql"))
            write(os.path.join(root, "supabase", "tests", "fixture.sql"))
            write(os.path.join(root, "tests", "database", "47_x.sql"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_unrelated_directory_is_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "docs", "scratch.sql"))
            self.assertEqual(guard.find_stray_sql(root), ["docs/scratch.sql"])

    def test_nested_sql_under_canonical_migrations_is_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "supabase", "migrations", "nested", "dead.sql"))
            self.assertEqual(
                guard.find_stray_sql(root),
                ["supabase/migrations/nested/dead.sql"],
            )

    def test_mixed_case_extensions_are_flagged(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "supabase", "migrations", "dead.SQL"))
            write(os.path.join(root, "Approval.Sql"))
            self.assertEqual(
                guard.find_stray_sql(root),
                ["Approval.Sql", "supabase/migrations/dead.SQL"],
            )

    def test_non_sql_files_are_ignored(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "README.md"))
            write(os.path.join(root, "src", "schema.ts"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_dependency_and_generated_trees_are_skipped(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "node_modules", "pkg", "setup.sql"))
            write(os.path.join(root, "target", "debug", "generated.sql"))
            write(os.path.join(root, ".next", "cache", "generated.sql"))
            self.assertEqual(guard.find_stray_sql(root), [])

    def test_exact_pinned_stray_is_reported_without_failing(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, APPROVED))
            baseline = write_baseline(root)
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 0)
            self.assertIn("[pinned]", stderr.getvalue())

    def test_new_stray_fails_with_correct_pinned_baseline(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, APPROVED))
            write(os.path.join(root, "new.sql"))
            baseline = write_baseline(root)
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_json_cannot_expand_allowlist_to_authorize_new_stray(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, APPROVED))
            write(os.path.join(root, "new.sql"))
            baseline = write_baseline(root, [APPROVED, "new.sql"])
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_json_cannot_replace_pinned_exception(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, "new.sql"))
            baseline = write_baseline(root, ["new.sql"])
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_duplicate_allowlist_entry_fails(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, APPROVED))
            baseline = write_baseline(root, [APPROVED, APPROVED])
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_missing_baseline_fails_closed(self):
        with tempfile.TemporaryDirectory() as root:
            write(os.path.join(root, APPROVED))
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(
                    guard.main(["--root", root, "--baseline", os.path.join(root, "missing.json")]),
                    1,
                )

    def test_stale_pinned_exception_fails(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = write_baseline(root)
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_malformed_baseline_fails_closed(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = os.path.join(root, "baseline.json")
            with open(baseline, "w", encoding="utf-8") as fh:
                fh.write("{")
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_code_allowlist_contains_only_exact_approved_path(self):
        self.assertEqual(guard.APPROVED_KNOWN_STRAY_MIGRATIONS, (APPROVED,))

    def test_pinned_content_change_fails(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = write_baseline(root)
            write(os.path.join(root, APPROVED))
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 0)
            write(os.path.join(root, APPROVED), "-- migration\nGRANT ALL TO anon;\n")
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_pinned_path_without_content_pin_fails(self):
        with tempfile.TemporaryDirectory() as root:
            baseline = write_baseline(root)
            write(os.path.join(root, APPROVED))
            with mock.patch.dict(guard.APPROVED_KNOWN_STRAY_SHA256, {}, clear=True):
                with contextlib.redirect_stderr(io.StringIO()):
                    self.assertEqual(guard.main(["--root", root, "--baseline", baseline]), 1)

    def test_reviewed_content_pin_matches_shipped_file(self):
        shipped = os.path.join(REPO, APPROVED)
        with open(shipped, "rb") as fh:
            self.assertEqual(
                hashlib.sha256(fh.read()).hexdigest(),
                REVIEWED_PINS[APPROVED],
            )

    def test_canonical_migration_directory_is_explicit(self):
        self.assertIn(os.path.join("supabase", "migrations"), guard.ALLOWED_DIRS)


if __name__ == "__main__":
    unittest.main()
