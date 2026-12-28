#!/usr/bin/env python3
"""Regression tests for the historical Git secret scanner."""
from __future__ import annotations

import importlib.util
import io
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "security_launch_audit.py"
SPEC = importlib.util.spec_from_file_location("security_launch_audit", SCRIPT)
AUDIT = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(AUDIT)


class HistoricalSecretScanTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.repo = Path(self.temp.name)
        subprocess.run(["git", "init", "-q", str(self.repo)], check=True)
        subprocess.run(["git", "config", "user.email", "security-test@example.invalid"], cwd=self.repo, check=True)
        subprocess.run(["git", "config", "user.name", "Security Scanner Test"], cwd=self.repo, check=True)

    def tearDown(self) -> None:
        self.temp.cleanup()

    def commit_path(self, path: str, content: str | bytes) -> None:
        target = self.repo / path
        target.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            target.write_bytes(content)
        else:
            target.write_text(content, encoding="utf-8")
        subprocess.run(["git", "add", path], cwd=self.repo, check=True)
        subprocess.run(["git", "commit", "-qm", "fixture"], cwd=self.repo, check=True)

    def commit_file(self, content: str | bytes) -> None:
        self.commit_path("fixture.txt", content)

    def test_clean_history_passes(self) -> None:
        self.commit_file("ordinary business configuration\n")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

    def test_removed_secret_is_still_found_in_history(self) -> None:
        historical_token = "ghp_" + ("A" * 36)
        self.commit_file("old value: " + historical_token + "\n")
        self.commit_file("secret removed from current tree\n")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)
        self.assertIn("fixture.txt", findings[0])

    def test_binary_blob_is_not_scanned_as_text(self) -> None:
        token = b"ghp_" + (b"A" * 36)
        self.commit_file(b"binary\x00payload:" + token)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

    def test_shallow_checkout_is_blocked(self) -> None:
        self.commit_file("ordinary\n")
        (self.repo / ".git" / "shallow").write_text("synthetic shallow marker\n", encoding="utf-8")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIn("shallow", blocker or "")

    def test_truncated_git_object_stream_is_blocked(self) -> None:
        self.commit_file("ordinary history content" + chr(10))

        class TruncatedStdout:
            def __init__(self, stdin: io.BytesIO) -> None:
                self.stdin = stdin
                self.body_read = False

            def readline(self) -> bytes:
                requested_sha = self.stdin.getvalue().decode("ascii").strip()
                return f"{requested_sha} blob 128".encode("ascii") + bytes([10])

            def read(self, size: int = -1) -> bytes:
                if self.body_read:
                    return b""
                self.body_read = True
                return b"short"

            def close(self) -> None:
                return None

        class TruncatedProcess:
            def __init__(self) -> None:
                self.stdin = io.BytesIO()
                self.stdout = TruncatedStdout(self.stdin)
                self.returncode = 0

            def wait(self, timeout: int | None = None) -> int:
                return 0

            def kill(self) -> None:
                self.returncode = -9

        real_popen = subprocess.Popen

        def truncate_cat_file(*args, **kwargs):
            command = args[0] if args else kwargs.get("args", [])
            if isinstance(command, (list, tuple)) and "cat-file" in command:
                return TruncatedProcess()
            return real_popen(*args, **kwargs)

        with patch.object(AUDIT.subprocess, "Popen", side_effect=truncate_cat_file):
            findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIn("Git object scan incomplete", blocker or "")

    def test_cat_file_start_failure_is_blocked_not_raised(self) -> None:
        self.commit_file("ordinary history" + chr(10))
        real_popen = subprocess.Popen

        def fail_cat_file(*args, **kwargs):
            command = args[0] if args else kwargs.get("args", [])
            if isinstance(command, (list, tuple)) and "cat-file" in command:
                raise OSError("unavailable")
            return real_popen(*args, **kwargs)

        with patch.object(AUDIT.subprocess, "Popen", side_effect=fail_cat_file):
            findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIn("Unable to start Git object scan", blocker or "")


    def test_documented_tesseract_wasm_false_positive_is_ignored(self) -> None:
        wasm_token = "AKIA" + "TYCACAMLQCQAUEBR"
        evidence = (
            f"The reported match {wasm_token} sits inside a "
            "3,807,148-character base64 run in "
            "public/tesseract/tesseract-core-lstm.wasm.js that decodes to a "
            "WASM binary. No credential is present."
        )
        self.commit_path("docs/operations/AVZ-29_RELEASE_EVIDENCE.md", evidence)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

    def test_same_aws_shaped_token_in_application_source_is_not_allowlisted(self) -> None:
        aws_token = "AKIA" + "1234567890ABCDEF"
        self.commit_path("src/security.ts", f"const key = '{aws_token}';\\n")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)
        self.assertIn("src/security.ts", findings[0])

    def test_secret_detector_regex_is_allowlisted_only_in_its_test_fixture(self) -> None:
        detector = r'(?<![A-Za-z0-9])AKIA[0-9A-Z]{16}(?![A-Za-z0-9])'
        fixture = (
            "import re\\n"
            "SECRET_PATTERNS = [re.compile(" + repr(detector) + ")]\\n"
            "def historical_secret_scan(): pass\\n"
        )
        self.commit_path("tests/security/test_historical_secret_scan.py", fixture)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertEqual(findings, [])

        self.commit_path("src/security.ts", fixture)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)
        self.assertIn("src/security.ts", findings[0])

    def test_modified_generated_tesseract_asset_is_not_excluded_from_history(self) -> None:
        aws_token = "AKIA" + "1234567890ABCDEF"
        self.commit_path("public/tesseract/tesseract-core-lstm.wasm.js", aws_token)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)
        self.assertIn("public/tesseract/tesseract-core-lstm.wasm.js", findings[0])

    def test_generated_asset_allowlist_requires_exact_path_and_blob_sha(self) -> None:
        path = "public/tesseract/tesseract-core-lstm.wasm.js"
        expected = AUDIT.GENERATED_ASSET_BLOB_SHA[path]
        self.assertTrue(AUDIT.is_verified_generated_asset_blob(path, expected))
        self.assertFalse(AUDIT.is_verified_generated_asset_blob(path, "0" * 40))
        self.assertFalse(AUDIT.is_verified_generated_asset_blob("src/security.ts", expected))

    def test_scanner_source_is_excluded_from_history(self) -> None:
        self.commit_path("scripts/security_launch_audit.py", "AKIA" + "1234567890ABCDEF")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

    def test_only_known_synthetic_aws_fixture_is_allowlisted(self) -> None:
        fixture = (
            "def test_aws_key_pattern_rejects_embedded_base64_like_substrings():\\n"
            f"    assert aws_pattern.search('{ 'AKIA' + '1234567890ABCDEF' }')\\n"
        )
        self.commit_path("tests/security/test_historical_secret_scan.py", fixture)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

        unexpected_token = "AKIA" + ("A" * 16)
        fixture_with_unexpected_token = fixture + f"UNEXPECTED = '{unexpected_token}'\\n"
        self.commit_path("tests/security/test_historical_secret_scan.py", fixture_with_unexpected_token)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)
        self.assertIn("tests/security/test_historical_secret_scan.py", findings[0])

    def test_placeholder_and_environment_indirection_are_not_secrets(self) -> None:
        placeholders = [
            (AUDIT.SECRET_PATTERNS[4], "SUPABASE_SERVICE_ROLE_KEY=your-service-role-key"),
            (AUDIT.SECRET_PATTERNS[5], "PAYSTACK_SECRET_KEY=process.env.PAYSTACK_SECRET_KEY"),
            (AUDIT.SECRET_PATTERNS[5], "RESEND_API_KEY=Deno.env.get('RESEND_API_KEY')"),
            (AUDIT.SECRET_PATTERNS[5], "PAYSTACK_SECRET_KEY=import.meta.env.PAYSTACK_SECRET_KEY"),
        ]
        for pattern, value in placeholders:
            with self.subTest(value=value):
                self.assertIsNone(pattern.search(value))

    def test_real_secret_literals_remain_detectable(self) -> None:
        aws_key = "AKIA" + "1234567890ABCDEF"
        paystack_value = "PAYSTACK_SECRET_KEY=sk_live_" + ("A" * 24)
        self.assertIsNotNone(AUDIT.SECRET_PATTERNS[3].search(aws_key))
        self.assertIsNotNone(AUDIT.SECRET_PATTERNS[5].search(paystack_value))

    def test_known_historical_security_examples_are_narrowly_allowlisted(self) -> None:
        wasm_token = "AKIA" + "TYCACAMLQCQAUEBR"
        github_fixture = "ghp_" + "abcdefghijklmnopqrstuvwxyz1234567890"
        stripe_fixture = "sk_live_" + "ABCDEFGHIJKLMNOPQRSTUVWX"
        aws_fixture = "AKIA" + "1234567890ABCDEF"
        aws_reserved_example = "AKIA" + "IOSFODNN7EXAMPLE"
        wasm_doc = (
            f"A flagged string ({wasm_token}) is an AWS-key-pattern match inside a "
            "3,807,148-character base64 run that decodes to a WASM binary in the "
            "vendored public/tesseract/tesseract-core-lstm.wasm.js. No credential is present."
        )
        cases = [
            (".gitleaks.toml", f'[[allowlists]]\\npaths = ["^scripts/security_launch_audit[.]py$"]\\nregexes = ["{wasm_token}"]\\n'),
            ("scripts/critical-excellence/redact-evidence.test.mjs", f'test("redacts credential-shaped strings, JWTs and bearer tokens", () => {{ const source = "token={github_fixture}"; }});'),
            ("AGENTS.md", f"Negative control: {stripe_fixture} still fails."),
            ("tests/security/test_security_launch_audit.py", f'def test_other_aws_candidates_in_gitleaks_config_are_not_allowed():\\n    line = \'example = "{aws_fixture}"\'\\n'),
            ("docs/operations/AVZ-29_REVIEWER_PACKAGE.md", wasm_doc),
            ("docs/operations/AVZ-29_RELEASE_EVIDENCE.md", wasm_doc),
            ("docs/operations/CLOSURE_LEDGER_2026-10-16.md", f"**Negative-tested.** Placing {aws_reserved_example} in a new src file makes control 2 return FAIL with src/__secret_probe__.ts named; removing the file returns it to WARN."),
            ("AGENTS.md", f"{wasm_token} is a byte sequence in the vendored Tesseract WASM payload and is allowlisted in scripts/security_launch_audit.py via KNOWN_BENIGN_TOKENS."),
            ("scripts/security/audit-infrastructure.mjs", f"const knownBenignTokens = new Set(['{wasm_token}']); const isBenign = token => knownBenignTokens.has(token);"),
            ("docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md", f"Negative control: a file containing {stripe_fixture} still fails."),
        ]
        for path, content in cases:
            with self.subTest(path=path):
                self.commit_path(path, content)
                findings, blocker = AUDIT.historical_secret_scan(self.repo)
                self.assertEqual(findings, [])
                self.assertIsNone(blocker)

    def test_empty_env_example_values_do_not_match_across_lines(self) -> None:
        self.commit_path(
            "supabase/functions/.env.example",
            "SUPABASE_SERVICE_ROLE_KEY=\nTURNSTILE_SECRET_KEY=\nTURNSTILE_REQUIRED=false\n",
        )
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

    def test_wasm_token_in_application_source_is_not_allowlisted(self) -> None:
        wasm_token = "AKIA" + "TYCACAMLQCQAUEBR"
        self.commit_path("src/secret.ts", f"const token = '{wasm_token}';")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)
        self.assertIn("src/secret.ts", findings[0])

    def test_generated_asset_path_filter_is_exact_and_deterministic(self) -> None:
        self.assertTrue(AUDIT.is_generated_asset_path("public/tesseract/tesseract-core-lstm.wasm.js"))
        self.assertFalse(AUDIT.is_generated_asset_path("public/tesseract/model.wasm.js"))
        self.assertFalse(AUDIT.is_generated_asset_path("src/vendor/library.min.js"))
        self.assertFalse(AUDIT.is_generated_asset_path("src/security.ts"))


if __name__ == "__main__":
    unittest.main()
