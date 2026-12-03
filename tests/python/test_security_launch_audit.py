import subprocess
import tempfile
import unittest
from pathlib import Path

from scripts import security_launch_audit as audit


class SecurityLaunchAuditTests(unittest.TestCase):
    def test_tesseract_wasm_assets_skip_only_the_aws_false_positive_pattern(self):
        for path in audit.TESSERACT_AWS_FALSE_POSITIVE_PATHS:
            patterns = audit.secret_patterns_for_path(path)
            self.assertNotIn(audit.AWS_ACCESS_KEY_PATTERN, patterns)
            self.assertEqual(len(patterns), len(audit.SECRET_PATTERNS) - 1)
            self.assertTrue(
                all(
                    pattern in patterns
                    for pattern in audit.SECRET_PATTERNS
                    if pattern is not audit.AWS_ACCESS_KEY_PATTERN
                )
            )

    def test_application_sources_keep_the_full_secret_pattern_set(self):
        patterns = audit.secret_patterns_for_path("src/lib/auth.ts")
        self.assertEqual(patterns, audit.SECRET_PATTERNS)
        self.assertIn(audit.AWS_ACCESS_KEY_PATTERN, patterns)

    def test_historical_scan_detects_a_secret_removed_from_the_current_tree(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(["git", "init", "-q"], cwd=root, check=True)
            subprocess.run(["git", "config", "user.email", "audit@example.invalid"], cwd=root, check=True)
            subprocess.run(["git", "config", "user.name", "Audit Test"], cwd=root, check=True)
            fake_key = "AKIA" + "1234567890ABCDEF"
            (root / "config.txt").write_text(fake_key + "\n", encoding="utf-8")
            subprocess.run(["git", "add", "config.txt"], cwd=root, check=True)
            subprocess.run(["git", "commit", "-qm", "add temporary test credential"], cwd=root, check=True)
            (root / "config.txt").write_text("clean\n", encoding="utf-8")
            subprocess.run(["git", "add", "config.txt"], cwd=root, check=True)
            subprocess.run(["git", "commit", "-qm", "remove temporary test credential"], cwd=root, check=True)

            previous_root = audit.ROOT
            audit.ROOT = root
            try:
                hits, commit_count = audit.historical_secret_hits()
            finally:
                audit.ROOT = previous_root

            self.assertEqual(commit_count, 2)
            self.assertTrue(any("config.txt@" in hit for hit in hits))
            self.assertTrue(any("AKIA" in hit for hit in hits))


if __name__ == "__main__":
    unittest.main()
