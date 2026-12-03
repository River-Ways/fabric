import subprocess
import tempfile
import unittest
from pathlib import Path

from scripts import security_launch_audit as audit


class SecurityLaunchAuditTests(unittest.TestCase):
    def test_exact_tesseract_literals_are_removed_but_other_keys_still_match(self):
        for path, literals in audit.SECRET_LITERAL_EXCEPTIONS.items():
            for literal in literals:
                cleaned = audit.secret_scan_content(path, literal)
                self.assertNotIn(literal, cleaned)
            candidate = audit.secret_scan_content(path, 'AKIA' + 'ABCDEF1234567890')
            self.assertRegex(candidate, audit.AWS_ACCESS_KEY_PATTERN)

    def test_no_secret_pattern_is_disabled_for_any_path(self):
        for path in audit.SECRET_LITERAL_EXCEPTIONS:
            self.assertEqual(audit.secret_patterns_for_path(path), audit.SECRET_PATTERNS)
        self.assertEqual(audit.secret_patterns_for_path('src/lib/auth.ts'), audit.SECRET_PATTERNS)

    def test_other_secret_patterns_remain_active_in_vendor_files(self):
        candidate = audit.secret_scan_content(
            'public/tesseract/tesseract-core-lstm.wasm.js',
            'sk_live_' + 'A' * 24,
        )
        self.assertRegex(candidate, audit.SECRET_PATTERNS[2])

    def test_historical_scan_detects_a_secret_removed_from_the_current_tree(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(['git', 'init', '-q'], cwd=root, check=True)
            subprocess.run(['git', 'config', 'user.email', 'audit@example.invalid'], cwd=root, check=True)
            subprocess.run(['git', 'config', 'user.name', 'Audit Test'], cwd=root, check=True)
            fake_key = 'AKIA' + '1234567890ABCDEF'
            (root / 'config.txt').write_text(fake_key + '\\n', encoding='utf-8')
            subprocess.run(['git', 'add', 'config.txt'], cwd=root, check=True)
            subprocess.run(['git', 'commit', '-qm', 'add temporary test credential'], cwd=root, check=True)
            (root / 'config.txt').write_text('clean\\n', encoding='utf-8')
            subprocess.run(['git', 'add', 'config.txt'], cwd=root, check=True)
            subprocess.run(['git', 'commit', '-qm', 'remove temporary test credential'], cwd=root, check=True)

            previous_root = audit.ROOT
            audit.ROOT = root
            try:
                hits, commit_count = audit.historical_secret_hits()
            finally:
                audit.ROOT = previous_root

            self.assertEqual(commit_count, 2)
            self.assertTrue(any('config.txt@' in hit for hit in hits))
            self.assertTrue(any('AKIA' in hit for hit in hits))
            first_hit = next(hit for hit in hits if 'config.txt@' in hit)
            blob_sha = first_hit.split('@', 1)[1].split(' ', 1)[0]
            self.assertEqual(len(blob_sha), 40)
            line_part = first_hit.split(' line ', 1)[1].split(' ', 1)[0]
            self.assertTrue(line_part.isdigit())


if __name__ == '__main__':
    unittest.main()
