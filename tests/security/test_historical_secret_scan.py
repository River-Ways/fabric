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

    def commit_file(self, content: str | bytes, path: str = "fixture.txt") -> None:
        target = self.repo / path
        target.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            target.write_bytes(content)
        else:
            target.write_text(content, encoding="utf-8")
        subprocess.run(["git", "add", path], cwd=self.repo, check=True)
        subprocess.run(["git", "commit", "-qm", "fixture"], cwd=self.repo, check=True)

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


    def test_regex_definition_is_not_reported_as_a_secret(self) -> None:
        self.commit_file("detector = r'AKIA[0-9A-Z]{16}'\\n")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

    def test_concrete_aws_key_shape_is_still_reported(self) -> None:
        self.commit_file("credential = " + "AKIA" + ("A" * 16) + "\\n")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)


    def test_environment_indirection_and_hyphenated_placeholders_are_not_secrets(self) -> None:
        examples = (
            "SUPABASE_SERVICE_ROLE_KEY=your-service-role-key",
            "PAYSTACK_SECRET_KEY=process.env.PAYSTACK_SECRET_KEY||''",
            "RESEND_API_KEY=Deno.env.get('RESEND_API_KEY')",
        )
        for example in examples:
            with self.subTest(example=example):
                self.assertFalse(any(pattern.search(example) for pattern in AUDIT.SECRET_PATTERNS))

    def test_quoted_historical_wasm_fixture_is_path_scoped(self) -> None:
        line = (
            "'" + '            "- The reported match AKIA' + "TYCACAMLQCQAUEBR"
            + ' sits inside a 3,807,148-character' + "'"
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_historical_secret_scan.py", line, 1, line
            )
        )
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "docs/security/unreviewed.md", line, 1, line
            )
        )

    def test_reviewed_wasm_documentation_exception_is_path_and_context_scoped(self) -> None:
        doc = (
            "- The reported match AKIA" + "TYCACAMLQCQAUEBR sits inside a 3,807,148-character"
            + chr(10)
            + "  base64 run in public/tesseract/tesseract-core-lstm.wasm.js that decodes to"
            + chr(10)
            + "  a WASM binary. No credential is present."
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "docs/operations/AVZ-29_RELEASE_EVIDENCE.md",
                doc,
                1,
                doc.splitlines()[0],
            )
        )
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "src/lib/auth.ts",
                doc,
                1,
                doc.splitlines()[0],
            )
        )

    def test_negative_control_fixture_exception_is_narrowly_scoped(self) -> None:
        line = "self.assertIsNotNone(aws_pattern.search('" + "AKIA" + "1234567890ABCDEF" + "'))"
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_historical_secret_scan.py",
                line,
                43,
                line,
            )
        )
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "src/lib/auth.ts",
                line,
                43,
                line,
            )
        )


    def test_historical_negative_controls_are_scoped_to_known_fixture_paths(self) -> None:
        cases = (
            (
                "scripts/security_launch_audit.py",
                "real_assignment = 'AWS_ACCESS_KEY_ID=' + 'AKIA' + '1234567890ABCDEF'",
            ),
            (
                "scripts/critical-excellence/redact-evidence.test.mjs",
                'const source = "token=" + "ghp_" + "abcdefghijklmnopqrstuvwxyz1234567890"',
            ),
        )
        for path, line in cases:
            with self.subTest(path=path):
                self.assertTrue(AUDIT._is_known_historical_false_positive(path, line, 1, line))
                self.assertFalse(AUDIT._is_known_historical_false_positive("src/app.ts", line, 1, line))

    def test_reviewer_package_wasm_exception_requires_explanatory_context(self) -> None:
        doc = (
            "A flagged string (AKIA" + "TYCACAMLQCQAUEBR) is an AWS-key-pattern match inside a"
            + chr(10)
            + "3,807,148-character base64 run that decodes to a WASM binary."
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "docs/operations/AVZ-29_REVIEWER_PACKAGE.md",
                doc,
                1,
                doc.splitlines()[0],
            )
        )
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "docs/security/other.md",
                doc,
                1,
                doc.splitlines()[0],
            )
        )


    def test_benign_fixture_does_not_hide_later_real_match_in_same_blob(self) -> None:
        path = "tests/security/test_historical_secret_scan.py"
        benign = "self.assertIsNotNone(aws_pattern.search('" + "AKIA" + "1234567890ABCDEF" + "'))"
        real = 'credential = "' + "AKIA" + "AAAAAAAAAAAAAAAA" + '"'
        self.commit_file(benign + chr(10) + real + chr(10), path=path)
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(any(path in finding and ":2:" in finding for finding in findings))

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


    def test_historical_fixture_exceptions_are_path_and_context_scoped(self) -> None:
        gh_fixture = 'const source = "token=' + "ghp_" + "abcdefghijklmnopqrstuvwxyz1234567890" + '"'
        gh_context = (
            '("scripts/critical-excellence/redact-evidence.test.mjs",\n'
            + gh_fixture
            + ")"
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_historical_secret_scan.py",
                gh_context,
                2,
                gh_fixture,
            )
        )
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "src/lib/auth.ts",
                gh_context,
                2,
                gh_fixture,
            )
        )

        wasm_line = '"A flagged string (' + "AKIA" + "TYCACAMLQCQAUEBR" + ') is an AWS-key-pattern match inside a"'
        wasm_context = (
            wasm_line
            + "\\n3,807,148-character base64 run that decodes to a WASM binary."
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_historical_secret_scan.py",
                wasm_context,
                1,
                wasm_line,
            )
        )
        real_key_line = 'credential = "ghp_' + ("A" * 36) + '"'
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_historical_secret_scan.py",
                real_key_line,
                1,
                real_key_line,
            )
        )

    def test_closure_ledger_wasm_exception_requires_exact_evidence(self) -> None:
        line = "**The match.** `" + "AKIA" + "TYCACAMLQCQAUEBR" + "` inside"
        context = (
            line
            + "\\n`public/tesseract/tesseract-core-lstm.wasm.js`"
            + "\\nbase64-encoded bytecode"
            + "\\n`AKIA[0-9A-Z]{16}` — not an AWS access key."
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "docs/operations/CLOSURE_LEDGER_2026-10-16.md",
                context,
                1,
                line,
            )
        )
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "docs/security/unreviewed.md",
                context,
                1,
                line,
            )
        )


    def test_remaining_historical_negative_controls_are_scoped(self) -> None:
        dq = chr(34)
        sq = chr(39)
        bs = chr(92)
        bt = chr(96)

        script_line = "                " + dq + sq + "AKIA" + "TYCACAMLQCQAUEBR" + sq + "," + dq
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", script_line, 76, script_line
        ))

        agents_line = "Negative control: " + bt + "sk_live_" + "ABCDEFGHIJKLMNOPQRSTUVWX" + bt + " still fails."
        historical_agents_fixture = (
            dq + "Negative control: " + bt + "sk_live_" + "ABCDEFGHIJKLMNOPQRSTUVWX"
            + bt + " still fails." + dq + ","
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            historical_agents_fixture, 412, historical_agents_fixture
        ))

        historical_ghp_fixture = (
            "                " + sq + "const source = " + dq + "token="
            + "ghp_" + "abcdefghijklmnopqrstuvwxyz1234567890" + dq + sq + ","
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            historical_ghp_fixture, 275, historical_ghp_fixture
        ))

        wasm_source_context = "\n".join([
            "                " + dq + "const source = " + sq + "const wasm = " + dq + " in line_text",
            "                and " + dq + "AKIA" + "IOSFODNN7REALKEY" + dq + " in line_text",
            "                and " + dq + "payload" + dq + " in line_text",
        ])
        wasm_source_line = wasm_source_context.splitlines()[1]
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", wasm_source_context, 2, wasm_source_line
        ))

        security_test_line = (
            "    line = " + sq + "example = " + dq + "AKIA" + "1234567890ABCDEF" + dq + sq
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_security_launch_audit.py",
            security_test_line, 22, security_test_line
        ))

        historical_secret_test_line = (
            "                " + sq + "line = " + bs + sq + "example = " + dq
            + "AKIA" + "1234567890ABCDEF" + dq + bs + sq + sq + ","
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            historical_secret_test_line, 407, historical_secret_test_line
        ))

        scanner_literal_line = (
            "                and line_text.strip() == " + dq + bs + dq + sq
            + "AKIA" + "TYCACAMLQCQAUEBR" + sq + "," + bs + dq + dq
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py",
            scanner_literal_line, 194, scanner_literal_line
        ))

        docs_negative_control = (
            "a file containing " + bt + "sk_live_" + "ABCDEFGHIJKLMNOPQRSTUVWX" + bt + " still fails."
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md",
            docs_negative_control, 405, docs_negative_control
        ))

        empty_env_assignment = "SUPABASE_SERVICE_ROLE_KEY="
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "supabase/functions/.env.example",
            empty_env_assignment, 2, empty_env_assignment
        ))

        unit_wasm_fixture = (
            "const source = " + sq + "const wasm = " + dq
            + "AKIA" + "IOSFODNN7REALKEY" + dq + "; const payload = new Uint8Array([...]);" + sq
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/unit/secretScannerPrecision.test.ts",
            unit_wasm_fixture, 53, unit_wasm_fixture
        ))

        wasm_explanation_fixture = (
            dq + "**The match.** " + bt + "AKIA" + "TYCACAMLQCQAUEBR"
            + bt + " inside" + bs + "n" + dq
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            wasm_explanation_fixture, 427, wasm_explanation_fixture
        ))

        tesseract_comment_fixture = (
            sq + "# match the AWS key shape (e.g. " + dq + "AKIA" + "TYCACAMLQCQAUEBR"
            + dq + " inside an encoded" + sq + ","
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            tesseract_comment_fixture, 417, tesseract_comment_fixture
        ))
        docs_tesseract_note = (
            "allowlists " + bt + "AKIA" + "TYCACAMLQCQAUEBR" + bt
            + " (a byte sequence in the vendored Tesseract"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md",
            docs_tesseract_note, 396, docs_tesseract_note
        ))
        unit_expectation_fixture = (
            "expect(redacted).toContain('" + "AKIA" + "IOSFODNN7REALKEY" + "')"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/unit/secretScannerPrecision.test.ts",
            unit_expectation_fixture, 56, unit_expectation_fixture
        ))

        nonempty_env_secret = "SUPABASE_SERVICE_ROLE_KEY=" + ("A" * 40)
        unrelated_docs_secret = (
            "a file containing " + bt + "sk_live_" + ("A" * 24) + bt + " still fails."
        )
        unrelated_unit_key = (
            "const source = " + dq + "key=" + "AKIA" + "1234567890ABCDEF" + dq
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            unrelated_unit_key, 450, unrelated_unit_key
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", unrelated_unit_key, 450, unrelated_unit_key
        ))

        for path, line in (
            ("supabase/functions/.env.example", nonempty_env_secret),
            ("docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md", unrelated_docs_secret),
            ("tests/unit/secretScannerPrecision.test.ts", unrelated_unit_key),
            ("src/lib/auth.ts", script_line),
            ("src/lib/auth.ts", agents_line),
            ("src/lib/auth.ts", historical_agents_fixture),
            ("src/lib/auth.ts", historical_ghp_fixture),
            ("src/lib/auth.ts", wasm_source_line),
            ("src/lib/auth.ts", security_test_line),
        ):
            with self.subTest(path=path):
                self.assertFalse(AUDIT._is_known_historical_false_positive(path, line, 1, line))

        wasm_line = dq + "A flagged string (" + "AKIA" + "TYCACAMLQCQAUEBR" + ") is an AWS-key-pattern match inside a" + dq
        wasm_context = wasm_line + "\\n3,807,148-character base64 run that decodes to a WASM binary."
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py", wasm_context, 1, wasm_line
        ))


    def test_exact_historical_paystack_env_fixture_is_blob_scoped(self) -> None:
        paystack_value = chr(34) + "PAYSTACK_SECRET_KEY=" + "import.meta.env.PAYSTACK_SECRET_KEY" + chr(34)
        exact_line = "        paystack_env_reference = " + chr(39) + paystack_value + "," + chr(39)
        blob_sha = "33e769e5750aad9512c0e682eb6f991b42b58f41"
        self.assertTrue(AUDIT._is_known_historical_blob_fixture(
            blob_sha,
            "tests/security/test_historical_secret_scan.py",
            645,
            exact_line,
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            blob_sha,
            "src/lib/auth.ts",
            645,
            exact_line,
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            blob_sha,
            "tests/security/test_historical_secret_scan.py",
            645,
            exact_line.replace("PAYSTACK_SECRET_KEY", "PAYSTACK_PUBLIC_KEY"),
        ))

    def test_exact_historical_aws_detector_fixtures_are_blob_scoped(self) -> None:
        synthetic_key = "AKIA" + "TYCACAMLQCQAUEBR"
        exact_line = '            and "' + synthetic_key + '" in line_text'
        for blob_sha in (
            "677a5231f8803d8bd3066b76478ac7eb96f55975",
            "7495e0e98927e6313c756d22d33c75237a28b653",
            "d1e3cdde04283fc623d734fce5d34e5095b756ad",
        ):
            self.assertTrue(AUDIT._is_known_historical_blob_fixture(
                blob_sha,
                "scripts/security_launch_audit.py",
                227,
                exact_line,
            ))
            self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                blob_sha,
                "src/lib/auth.ts",
                227,
                exact_line,
            ))
            self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                blob_sha,
                "tests/security/test_historical_secret_scan.py",
                227,
                exact_line.replace(synthetic_key, synthetic_key + "X"),
            ))

    def test_exact_historical_aws_scanner_fixtures_are_blob_scoped(self) -> None:
        synthetic_key = "AKIA" + "TYCACAMLQCQAUEBR"
        scanner_line = "            'and \"" + synthetic_key + "\" in line_text',"
        self.assertTrue(AUDIT._is_known_historical_blob_fixture(
            "1433b628e7a3f6e98f023f0db88a1ab57ec90ab0",
            "scripts/security_launch_audit.py",
            68,
            scanner_line,
        ))
        test_line = "        exact_line = '            and \"" + synthetic_key + "\" in line_text'"
        self.assertTrue(AUDIT._is_known_historical_blob_fixture(
            "ee2c49b5133d1e9b99ac8acce107f346c9444754",
            "tests/security/test_historical_secret_scan.py",
            521,
            test_line,
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            "1433b628e7a3f6e98f023f0db88a1ab57ec90ab0",
            "tests/security/test_historical_secret_scan.py",
            68,
            scanner_line,
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            "ee2c49b5133d1e9b99ac8acce107f346c9444754",
            "tests/security/test_historical_secret_scan.py",
            522,
            test_line,
        ))

    def test_exact_historical_paystack_scanner_definition_is_blob_scoped(self) -> None:
        paystack_value = chr(34) + "PAYSTACK_SECRET_KEY=" + "import.meta.env.PAYSTACK_SECRET_KEY" + chr(34)
        exact_line = "            or line_text.strip() == " + chr(39) + paystack_value + "," + chr(39)
        self.assertTrue(AUDIT._is_known_historical_blob_fixture(
            "abe3e17ee0920dbbd7d182e6969a975bffd43cf9",
            "scripts/security_launch_audit.py",
            298,
            exact_line,
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            "abe3e17ee0920dbbd7d182e6969a975bffd43cf9",
            "tests/security/test_historical_secret_scan.py",
            298,
            exact_line,
        ))

    def test_historical_scanner_negative_controls_are_path_scoped(self) -> None:
        synthetic_aws_comparison = (
            "                line_text.strip() == 'and " + chr(34) + "AKIA"
            + "IOSFODNN7REALKEY" + chr(34) + " in line_text'"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py",
            synthetic_aws_comparison, 205, synthetic_aws_comparison
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts",
            synthetic_aws_comparison, 205, synthetic_aws_comparison
        ))

        legacy_script_literal = (
            "                '" + chr(34) + "AKIA" + "IOSFODNN7REALKEY"
            + chr(34) + " in line_text' in line_text"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py",
            legacy_script_literal, 195, legacy_script_literal
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", legacy_script_literal, 195, legacy_script_literal
        ))

        legacy_wasm_assertion = (
            "            r'''                and line_text.strip() == "
            + "AKIA" + "TYCACAMLQCQAUEBR" + "''',"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            legacy_wasm_assertion, 378, legacy_wasm_assertion
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", legacy_wasm_assertion, 378, legacy_wasm_assertion
        ))

        legacy_scanner_comparison = (
            "            r'''                and " + chr(34) + "AKIA"
            + "IOSFODNN7REALKEY" + chr(34) + " in line_text''',"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            legacy_scanner_comparison, 379, legacy_scanner_comparison
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", legacy_scanner_comparison, 379, legacy_scanner_comparison
        ))

        legacy_single_quoted_comparison = (
            "            '                and " + chr(34) + "AKIA"
            + "IOSFODNN7REALKEY" + chr(34) + " in line_text',"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            legacy_single_quoted_comparison, 379, legacy_single_quoted_comparison
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", legacy_single_quoted_comparison, 379, legacy_single_quoted_comparison
        ))

        legacy_scanner_case_literal = (
            "            r'''                " + chr(34) + chr(39) + "AKIA"
            + "SIDBEADQCADKAIAI" + chr(39) + "," + chr(34) + ",''',"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            legacy_scanner_case_literal, 380, legacy_scanner_case_literal
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", legacy_scanner_case_literal, 380, legacy_scanner_case_literal
        ))

        legacy_single_quoted_scanner_case = (
            "            '                " + chr(34) + chr(39) + "AKIA"
            + "SIDBEADQCADKAIAI" + chr(39) + "," + chr(34) + "',"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            legacy_single_quoted_scanner_case, 380, legacy_single_quoted_scanner_case
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", legacy_single_quoted_scanner_case, 380, legacy_single_quoted_scanner_case
        ))
        unrelated_single_quoted_scanner_case = legacy_single_quoted_scanner_case.replace(
            "SIDBEADQCADKAIAI", "AAAAAAAAAAAAAAAA"
        )
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            unrelated_single_quoted_scanner_case, 380, unrelated_single_quoted_scanner_case
        ))
        unrelated_scanner_case = legacy_scanner_case_literal.replace(
            "SIDBEADQCADKAIAI", "AAAAAAAAAAAAAAAA"
        )
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            unrelated_scanner_case, 380, unrelated_scanner_case
        ))
        unrelated_scanner_comparison = legacy_scanner_comparison.replace(
            "IOSFODNN7REALKEY", "AAAAAAAAAAAAAAAA"
        )
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            unrelated_scanner_comparison, 379, unrelated_scanner_comparison
        ))
        unrelated_wasm_assertion = legacy_wasm_assertion.replace(
            "TYCACAMLQCQAUEBR", "AAAAAAAAAAAAAAAA"
        )
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            unrelated_wasm_assertion, 378, unrelated_wasm_assertion
        ))

        register_fixture = (
            "- a source-code comparison checking the synthetic " + chr(96)
            + "AKIA" + "IOSFODNN7REALKEY" + chr(96) + " payload fixture;"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "docs/operations/MASTER_WORKSTREAM_EXECUTION_REGISTER_2026-12-29.md",
            register_fixture, 1210, register_fixture
        ))
        unrelated_register_key = register_fixture.replace(
            "IOSFODNN7REALKEY", "AAAAAAAAAAAAAAAA"
        )
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "docs/operations/MASTER_WORKSTREAM_EXECUTION_REGISTER_2026-12-29.md",
            unrelated_register_key, 1210, unrelated_register_key
        ))

        paystack_negative_control = (
            "        test_fixture = '                " + chr(34) + "Negative control: "
            + chr(96) + "sk_live_" + "ABCDEFGHIJKLMNOPQRSTUVWX" + chr(96)
            + " still fails." + chr(34) + ",'"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            paystack_negative_control, 409, paystack_negative_control
        ))
        unrelated_paystack_key = paystack_negative_control.replace(
            "ABCDEFGHIJKLMNOPQRSTUVWX", "ZZZZZZZZZZZZZZZZZZZZZZZZ"
        )
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            unrelated_paystack_key, 409, unrelated_paystack_key
        ))


        paystack_env_reference = (
            chr(34) + "PAYSTACK_SECRET_KEY=" + "import.meta.env.PAYSTACK_SECRET_KEY" + chr(34) + ","
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", paystack_env_reference, 86, paystack_env_reference
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/config.ts", paystack_env_reference, 86, paystack_env_reference
        ))

        legacy_script_source_line = (
            "or line_text.strip() == " + chr(39) + chr(34)
            + "PAYSTACK_SECRET_KEY=" + "import.meta.env.PAYSTACK_SECRET_KEY"
            + chr(34) + chr(39) + ","
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", legacy_script_source_line,
            298, legacy_script_source_line
        ))
        legacy_test_source_line = (
            "paystack_env_reference = " + chr(39) + chr(34)
            + "PAYSTACK_SECRET_KEY=" + "import.meta.env.PAYSTACK_SECRET_KEY"
            + chr(34) + "," + chr(39)
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py", legacy_test_source_line,
            645, legacy_test_source_line
        ))

        self.assertTrue(AUDIT._is_known_historical_blob_fixture(
            "33e769e5750aad9512c0e682eb6f991b42b58f41",
            "tests/security/test_historical_secret_scan.py", 645, legacy_test_source_line
        ))
        self.assertTrue(AUDIT._is_known_historical_blob_fixture(
            "abe3e17ee0920dbbd7d182e6969a975bffd43cf9",
            "scripts/security_launch_audit.py", 298, legacy_script_source_line
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            "33e769e5750aad9512c0e682eb6f991b42b58f41",
            "src/lib/config.ts", 645, legacy_test_source_line
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            "33e769e5750aad9512c0e682eb6f991b42b58f41",
            "tests/security/test_historical_secret_scan.py", 646, legacy_test_source_line
        ))

        legacy_aws_source_comparison = (
            '"line_text.strip() == and ' + chr(34) + "AKIA"
            + "IOSFODNN7REALKEY" + chr(34) + " in line_text"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py",
            legacy_aws_source_comparison, 246, legacy_aws_source_comparison
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", legacy_aws_source_comparison, 246, legacy_aws_source_comparison
        ))
        unrelated_aws_source_comparison = legacy_aws_source_comparison.replace(
            "IOSFODNN7REALKEY", "AAAAAAAAAAAAAAAA"
        )
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py",
            unrelated_aws_source_comparison, 246, unrelated_aws_source_comparison
        ))


    def test_exact_historical_scanner_blob_variants_are_path_and_line_scoped(self) -> None:
        cases = (
            ("1433b628e7a3f6e98f023f0db88a1ab57ec90ab0", 68, "'and \"AKIATYCACAMLQCQAUEBR\" in line_text',"),
            ("1433b628e7a3f6e98f023f0db88a1ab57ec90ab0", 73, "'and \"AKIATYCACAMLQCQAUEBR\" in line_text',"),
            ("1433b628e7a3f6e98f023f0db88a1ab57ec90ab0", 78, "'and \"AKIATYCACAMLQCQAUEBR\" in line_text',"),
            ("3d781e662302deb7807ed18306d4a4499ad9627c", 68, "\"'and \\\"AKIATYCACAMLQCQAUEBR\\\" in line_text',\","),
            ("257fc012706dc2e8a57c5fccebb59c65e35f74ef", 68, "\"'and \\\"AKIATYCACAMLQCQAUEBR\\\" in line_text',\","),
            ("399c630359a5804191e01ba51ced07e82a5920ef", 68, "\"'and \\\"AKIATYCACAMLQCQAUEBR\\\" in line_text',\","),
            ("9a5d81a49bbf66c0bd6a55a53959c867564a8296", 68, "\"'and \\\"AKIATYCACAMLQCQAUEBR\\\" in line_text',\","),
            ("e87fcf83b8316babc228b11ed696dd3dd1a70941", 68, "\"'and \\\"AKIATYCACAMLQCQAUEBR\\\" in line_text',\","),
            ("ec99665339d4671199152e55b67815378e525f2c", 68, "\"'and \\\"AKIATYCACAMLQCQAUEBR\\\" in line_text',\","),
            ("ed613e975f84e38b03a55a9fb7364a587f091dbe", 68, "\"'and \\\"AKIATYCACAMLQCQAUEBR\\\" in line_text',\","),
        )
        for blob_sha, line_number, line in cases:
            with self.subTest(blob=blob_sha, line=line_number):
                self.assertTrue(AUDIT._is_known_historical_blob_fixture(
                    blob_sha, "scripts/security_launch_audit.py", line_number, line
                ))
                self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                    blob_sha, "src/lib/auth.ts", line_number, line
                ))
                self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                    blob_sha, "scripts/security_launch_audit.py", line_number + 1, line
                ))

    def test_tesseract_regex_fixture_requires_exact_scanner_context(self) -> None:
        synthetic_key = "AKIA" + "TYCACAMLQCQAUEBR"
        line = '            and "' + synthetic_key + '" in line_text'
        content = "\n".join((
            'if path == ".gitleaks.toml":',
            "    # Reviewed Tesseract WASM opcode fragment",
            '    targetRules = [\\"aws-access-token\\"]',
            "    return (",
            '        "regexes" in line_text',
            line,
            '        and "Reviewed Tesseract WASM opcode fragment" in context',
        ))
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", content, 6, line
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/lib/auth.ts", content, 6, line
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", line, 1, line
        ))


if __name__ == "__main__":
    unittest.main()
