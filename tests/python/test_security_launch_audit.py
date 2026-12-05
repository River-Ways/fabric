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


    def test_redaction_fixture_is_ignored_only_in_its_test_file(self):
        token = 'ghp_' + 'A' * 36
        fixture = f'test redacts credential-shaped strings; const source = "token={token} Bearer abc.def.ghi"'
        test_path = 'scripts/critical-excellence/redact-evidence.test.mjs'
        cleaned = audit.secret_scan_content(test_path, fixture)
        self.assertIsNone(audit.SECRET_PATTERNS[1].search(cleaned))
        self.assertIsNotNone(audit.SECRET_PATTERNS[1].search(audit.secret_scan_content('src/app.ts', fixture)))

    def test_documented_negative_control_is_narrowly_ignored(self):
        token = 'sk_live_' + 'A' * 24
        guide_fixture = f'Negative control: \x60{token}\x60 still fails'
        cleaned = audit.secret_scan_content('AGENTS.md', guide_fixture)
        self.assertIsNone(audit.SECRET_PATTERNS[2].search(cleaned))

        reconciliation_fixture = f'a file containing \x60{token}\x60 still fails'
        cleaned = audit.secret_scan_content('docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md', reconciliation_fixture)
        self.assertIsNone(audit.SECRET_PATTERNS[2].search(cleaned))
        self.assertIsNotNone(audit.SECRET_PATTERNS[2].search(audit.secret_scan_content('src/app.ts', guide_fixture)))

    def test_aws_false_positive_requires_wasm_base64_context(self):
        token = 'AKIA' + 'A' * 16
        fixture = f'The reported match {token} sits inside a base64 run of the vendored WASM payload.'
        cleaned = audit.secret_scan_content('docs/operations/AVZ-29_RELEASE_EVIDENCE.md', fixture)
        self.assertIsNone(audit.AWS_ACCESS_KEY_PATTERN.search(cleaned))
        self.assertIsNotNone(audit.AWS_ACCESS_KEY_PATTERN.search(audit.secret_scan_content('docs/other.md', fixture)))

    def test_reserved_aws_example_is_ignored_only_in_its_allowlist(self):
        token = 'AKIA' + '123456789' + 'EXAMPLE'
        fixture = f"const knownBenignTokens=new Set(['{token}'])"
        cleaned = audit.secret_scan_content('scripts/security/audit-infrastructure.mjs', fixture)
        self.assertIsNone(audit.AWS_ACCESS_KEY_PATTERN.search(cleaned))
        self.assertIsNotNone(audit.AWS_ACCESS_KEY_PATTERN.search(audit.secret_scan_content('src/app.ts', fixture)))

    def test_environment_variable_references_are_not_hardcoded_provider_secrets(self):
        pattern = audit.SECRET_PATTERNS[-1]
        self.assertIsNone(pattern.search("const PAYSTACK_SECRET_KEY=process.env.PAYSTACK_SECRET_KEY||''"))
        self.assertIsNone(pattern.search("const RESEND_API_KEY=Deno.env.get('RESEND_API_KEY')"))
        self.assertIsNotNone(pattern.search("const PAYSTACK_SECRET_KEY='sk_live_" + "A" * 24 + "'"))


    def test_tesseract_wasm_false_positive_in_operating_guide_is_narrowly_ignored(self):
        token = 'AKIA' + 'A' * 16
        fixture = (
            f'\x60{token}\x60 (a byte sequence in the vendored Tesseract WASM payload) is\n'
            'allowlisted in the scanner.'
        )
        cleaned = audit.secret_scan_content('AGENTS.md', fixture)
        self.assertIsNone(audit.AWS_ACCESS_KEY_PATTERN.search(cleaned))
        self.assertIsNotNone(audit.AWS_ACCESS_KEY_PATTERN.search(audit.secret_scan_content('src/app.ts', fixture)))

    def test_wasm_false_positive_in_reviewer_evidence_is_narrowly_ignored(self):
        token = 'AKIA' + 'A' * 16
        fixture = (
            f'A flagged string (\x60{token}\x60) is an AWS-key-pattern match inside a\n'
            '3,807,148-character base64 run that decodes to a WASM binary.'
        )
        cleaned = audit.secret_scan_content('docs/operations/AVZ-29_REVIEWER_PACKAGE.md', fixture)
        self.assertIsNone(audit.AWS_ACCESS_KEY_PATTERN.search(cleaned))

    def test_documented_negative_aws_probe_is_narrowly_ignored(self):
        token = 'AKIA' + 'A' * 16
        fixture = (
            f'**Negative-tested.** Placing \x60{token}\x60 in a new src file makes\n'
            'control 2 return FAIL with src/__secret_probe__.ts named.'
        )
        cleaned = audit.secret_scan_content('docs/operations/CLOSURE_LEDGER_2026-10-16.md', fixture)
        self.assertIsNone(audit.AWS_ACCESS_KEY_PATTERN.search(cleaned))

    def test_split_live_key_negative_control_is_narrowly_ignored(self):
        token = 'sk_live_' + 'A' * 24
        fixture = f'a file containing \x60{token}\x60 still fails.'
        cleaned = audit.secret_scan_content('docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md', fixture)
        self.assertIsNone(audit.SECRET_PATTERNS[2].search(cleaned))

    def test_sms_readme_your_placeholder_is_not_a_secret(self):
        fixture = 'SUPABASE_SERVICE_ROLE_KEY=your-service-role-key'
        self.assertIsNone(audit.SECRET_PATTERNS[4].search(fixture))
        self.assertIsNotNone(audit.SECRET_PATTERNS[4].search('SUPABASE_SERVICE_ROLE_KEY=sk_live_' + 'A' * 24))


    def test_multiline_tesseract_allowlist_context_is_recognized(self):
        token = 'AKIA' + 'A' * 16
        fixture = (
            f'allowlists \x60{token}\x60 (a byte sequence in the vendored Tesseract\n'
            'WASM payload); the JS audit did not.'
        )
        cleaned = audit.secret_scan_content(
            'docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md',
            fixture,
        )
        self.assertIsNone(audit.AWS_ACCESS_KEY_PATTERN.search(cleaned))


if __name__ == '__main__':
    unittest.main()
