#!/usr/bin/env python3
"""Catch missing Cargo workspace members and stale lockfile membership."""

from pathlib import Path
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[1]


class RustWorkspaceManifestTests(unittest.TestCase):
    def test_every_workspace_member_has_a_manifest(self):
        root = tomllib.loads((ROOT / "Cargo.toml").read_text(encoding="utf-8"))
        members = root["workspace"]["members"]
        self.assertTrue(members, "workspace must declare at least one member")

        for member in members:
            with self.subTest(member=member):
                member_path = (ROOT / member).resolve()
                self.assertTrue(member_path.is_relative_to(ROOT), "workspace member must stay inside the repository")
                self.assertTrue(member_path.is_dir(), f"workspace member directory is missing: {member}")
                manifest_path = member_path / "Cargo.toml"
                self.assertTrue(manifest_path.is_file(), f"workspace member manifest is missing: {member}")
                package = tomllib.loads(manifest_path.read_text(encoding="utf-8"))["package"]
                self.assertTrue(package.get("name"), f"workspace member has no package name: {member}")

    def test_lockfile_contains_every_local_workspace_package(self):
        root = tomllib.loads((ROOT / "Cargo.toml").read_text(encoding="utf-8"))
        lock = tomllib.loads((ROOT / "Cargo.lock").read_text(encoding="utf-8"))
        member_names = {
            tomllib.loads(((ROOT / member) / "Cargo.toml").read_text(encoding="utf-8"))["package"]["name"]
            for member in root["workspace"]["members"]
        }
        locked_local_names = {
            package["name"]
            for package in lock.get("package", [])
            if "source" not in package
        }
        self.assertLessEqual(member_names, locked_local_names)


if __name__ == "__main__":
    unittest.main(verbosity=2)
