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

    def test_scanner_regex_definitions_are_scoped_false_positives(self) -> None:
        detector = r"""re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\\s*[:=].*process\\.env.*Deno\\.env')"""
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", detector, 21, detector
        ))
        # Historical revisions escaped the regex twice in source; that is still
        # a detector definition, not a credential assignment.
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", detector, 21, detector
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/config.ts", detector, 21, detector
        ))

        aws_detector = 'self.commit_file("detector = r\'AKIA[0-9A-Z]{16}\'\\\\n")'
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py", aws_detector, 58, aws_detector
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/config.ts", aws_detector, 58, aws_detector
        ))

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

    def test_standalone_re_compile_detector_is_not_reported_as_a_secret(self) -> None:
        detector = r"""re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\\\\s*[:=].*process\\\\.env.*Deno\\\\.env')"""
        self.assertTrue(AUDIT._is_regex_pattern_definition(detector))
        # Regex entries inside SECRET_PATTERNS lists have a trailing comma.
        self.assertTrue(AUDIT._is_regex_pattern_definition(detector + ","))
        self.assertFalse(AUDIT._is_regex_pattern_definition(detector + " + credential"))
        self.commit_file(detector + chr(10), path="scripts/security_launch_audit.py")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertEqual(findings, [])
        self.assertIsNone(blocker)

    def test_concrete_aws_key_shape_is_still_reported(self) -> None:
        self.commit_file("credential = " + "AKIA" + ("A" * 16) + "\\n")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(findings)

    def test_real_key_in_array_is_not_hidden_by_brackets(self) -> None:
        key = "AKIA" + ("A" * 16)
        self.commit_file('const credentials = ["' + key + '"]\\n', path="src/config.ts")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(any("src/config.ts" in finding for finding in findings))

    def test_real_key_sharing_line_with_regex_is_not_suppressed(self) -> None:
        key = "AKIA" + ("A" * 16)
        line = 'const detector = r"AKIA[0-9A-Z]{16}" + "' + key + '"'
        self.commit_file(line + "\\n", path="src/config.ts")
        findings, blocker = AUDIT.historical_secret_scan(self.repo)
        self.assertIsNone(blocker)
        self.assertTrue(any("src/config.ts" in finding for finding in findings))

    def test_required_audit_file_read_failure_raises(self) -> None:
        with self.assertRaises(RuntimeError):
            AUDIT.read(self.repo / "missing-required-file.ts")


    def test_environment_indirection_and_hyphenated_placeholders_are_not_secrets(self) -> None:
        examples = (
            "SUPABASE_SERVICE_ROLE_KEY=your-service-role-key",
            "PAYSTACK_SECRET_KEY=process.env.PAYSTACK_SECRET_KEY||''",
            "RESEND_API_KEY=Deno.env.get('RESEND_API_KEY')",
        )
        for example in examples:
            with self.subTest(example=example):
                self.assertFalse(any(pattern.search(example) for pattern in AUDIT.SECRET_PATTERNS))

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


    def test_old_environment_and_allowlist_examples_are_path_scoped(self) -> None:
        placeholder_line = (
            '(AUDIT.SECRET_PATTERNS[5], "PAYSTACK_SECRET_KEY=process.env.PAYSTACK_SECRET_KEY"),'
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            placeholder_line, 192, placeholder_line
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/config.ts", placeholder_line, 192, placeholder_line
        ))

        negative_fixture = (
            'test_fixture = \'                "Negative control: `sk_live_'
            + "ABCDEFGHIJKLMNOPQRSTUVWX"
            + '` still fails.",\''
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            negative_fixture, 390, negative_fixture
        ))

        wasm_token = "AKIA" + "TYCACAMLQCQAUEBR"
        gitleaks_lines = [
            '[[allowlists]]',
            'description = "Reviewed Tesseract WASM opcode fragment in the launch-audit regression test"',
            'targetRules = ["aws-access-token"]',
            'regexes = ["' + wasm_token + '"]',
        ]
        gitleaks_line = gitleaks_lines[3]
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            ".gitleaks.toml", "\\n".join(gitleaks_lines), 4, gitleaks_line
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "docs/security/unreviewed.md", "\\n".join(gitleaks_lines), 3, gitleaks_line
        ))

        scanner_line = (
            "        if path == '.gitleaks.toml' and ('Tesseract WASM opcode fragment' in text "
            "or '[A]KIA[T]YCACAMLQCQAUEBR' in text or 'AKIA" + "TYCACAMLQCQAUEBR" + chr(39) + " in text):"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", scanner_line, 72, scanner_line
        ))

        sidbead_line = '                "' + "'AKIA" + "SIDBEADQCADKAIAI" + "'," + '",'
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py", sidbead_line, 77, sidbead_line
        ))

        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "scripts/security_launch_audit.py",
            '                line_text.strip() == \'and "' + "AKIA" + "IOSFODNN7REALKEY" + '" in line_text\'',
            205,
            '                line_text.strip() == \'and "' + "AKIA" + "IOSFODNN7REALKEY" + '" in line_text\'',
        ))
        legacy_assertion = (
            "line = " + chr(92) + "'example = " + chr(92) + '"'
            + "AKIA" + "1234567890ABCDEF" + chr(92) + '"' + chr(92) + "'"
        )
        self.assertTrue(AUDIT._is_known_historical_false_positive(
            "tests/security/test_historical_secret_scan.py",
            legacy_assertion, 407, legacy_assertion
        ))
        self.assertFalse(AUDIT._is_known_historical_false_positive(
            "src/config.ts", legacy_assertion, 407, legacy_assertion
        ))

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
        gh_fixture = 'const source = "token=ghp_abcdefghijklmnopqrstuvwxyz1234567890"'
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

        wasm_line = '"A flagged string (AKIATYCACAMLQCQAUEBR) is an AWS-key-pattern match inside a"'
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
        line = "**The match.** `AKIATYCACAMLQCQAUEBR` inside"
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
        script_line = "                \"'AKIATYCACAMLQCQAUEBR',\","
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "scripts/security_launch_audit.py",
                script_line,
                76,
                script_line,
            )
        )
        agents_line = "Negative control: `sk_live_ABCDEFGHIJKLMNOPQRSTUVWX` still fails."
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "AGENTS.md",
                agents_line,
                6640,
                agents_line,
            )
        )
        security_test_line = '    line = \'example = "AKIA1234567890ABCDEF"\''
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_security_launch_audit.py",
                security_test_line,
                22,
                security_test_line,
            )
        )
        for path, line in (
            ("src/lib/auth.ts", script_line),
            ("src/lib/auth.ts", agents_line),
            ("src/lib/auth.ts", security_test_line),
        ):
            with self.subTest(path=path, line=line):
                self.assertFalse(
                    AUDIT._is_known_historical_false_positive(path, line, 1, line)
                )

        wasm_line = '"- The reported match AKIATYCACAMLQCQAUEBR sits inside a"'
        wasm_context = (
            wasm_line
            + "\\n3,807,148-character base64 run that decodes to a WASM binary."
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_historical_secret_scan.py",
                wasm_context,
                80,
                wasm_line,
            )
        )


    def test_historical_scanner_source_examples_are_not_misreported(self) -> None:
        register_fixture = (
            "- a source-code comparison checking the synthetic `"
            + "AKIA" + "IOSFODNN7REALKEY" + "` payload fixture;"
        )
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "docs/operations/MASTER_WORKSTREAM_EXECUTION_REGISTER_2026-12-29.md",
                register_fixture,
                1210,
                register_fixture,
            )
        )
        scanner_cases = (
            r'''                and line_text.strip() == "\"'AKIATYCACAMLQCQAUEBR',\""''',
            r'''                and "AKIAIOSFODNN7REALKEY" in line_text''',
            "                \"'AKIA" + "SIDBEADQCADKAIAI',\"",
        )
        for line in scanner_cases:
            with self.subTest(line=line):
                self.assertTrue(
                    AUDIT._is_known_historical_false_positive(
                        "scripts/security_launch_audit.py", line, 1, line
                    )
                )

        test_fixture = '                "Negative control: `sk_live_ABCDEFGHIJKLMNOPQRSTUVWX` still fails.",'
        self.assertTrue(
            AUDIT._is_known_historical_false_positive(
                "tests/security/test_historical_secret_scan.py",
                test_fixture,
                412,
                test_fixture,
            )
        )
        self.assertFalse(
            AUDIT._is_known_historical_false_positive(
                "src/lib/auth.ts", test_fixture, 412, test_fixture
            )
        )


    def test_exact_historical_detector_blobs_are_scoped_to_immutable_objects(self) -> None:
        aws_line = r"re.compile(r'(?<![A-Za-z0-9])AKIA[0-9A-Z]{16}(?![A-Za-z0-9])'),"
        aws_fixtures = (
            ("10e7a65c6fbe7bf2090ffbc975e30ff880bb2747", "tests/security/test_historical_secret_scan.py", 378),
            ("1433b628e7a3f6e98f023f0db88a1ab57ec90ab0", "scripts/security_launch_audit.py", 68),
            ("18412314d6c7e0f3adb8b9a5f737075c6638598c", "tests/security/test_historical_secret_scan.py", 476),
            ("1db61b8a00e746bf2209ccb03effa7271937d670", "tests/security/test_historical_secret_scan.py", 417),
            ("257fc012706dc2e8a57c5fccebb59c65e35f74ef", "scripts/security_launch_audit.py", 68),
            ("2e26f85c41f12f097dd57008f9593560e67b0651", "tests/security/test_historical_secret_scan.py", 510),
        )
        for sha, path, line_number in aws_fixtures:
            with self.subTest(sha=sha):
                self.assertTrue(AUDIT._is_known_historical_blob_fixture(
                    sha, path, line_number, aws_line
                ))
                self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                    sha, "src/lib/auth.ts", line_number, aws_line
                ))
                self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                    sha, path, line_number + 1, aws_line
                ))
                self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                    sha, path, line_number, aws_line.replace("{16}", "{20}")
                ))

        named_key_line = r"re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*[:=].*process\.env.*Deno\.env', re.I),"
        named_key_fixtures = (
            ("01b2cc625a31a41bff0f02363cc5b36661895ac6", "scripts/security_launch_audit.py", 86),
            ("35f8cad49d7781d2a4f8b9c5e6f14d29f87a5137", "scripts/security_launch_audit.py", 86),
            ("3730d99faebfb4be9fe885501e76d08b9c0891a9", "scripts/security_launch_audit.py", 86),
        )
        for sha, path, line_number in named_key_fixtures:
            with self.subTest(sha=sha):
                self.assertTrue(AUDIT._is_known_historical_blob_fixture(
                    sha, path, line_number, named_key_line
                ))
                self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                    sha, "src/lib/config.ts", line_number, named_key_line
                ))
                self.assertFalse(AUDIT._is_known_historical_blob_fixture(
                    sha, path, line_number, named_key_line.replace("PAYSTACK_SECRET_KEY", "PAYSTACK_PUBLIC_KEY")
                ))

        env_fixture_line = 'paystack_env_reference = \'"PAYSTACK_SECRET_KEY=import.meta.env.PAYSTACK_SECRET_KEY",\','
        env_fixture_sha = "33e769e5750aad9512c0e682eb6f991b42b58f41"
        self.assertTrue(AUDIT._is_known_historical_blob_fixture(
            env_fixture_sha, "tests/security/test_historical_secret_scan.py", 645, env_fixture_line
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            env_fixture_sha, "src/lib/config.ts", 645, env_fixture_line
        ))
        self.assertFalse(AUDIT._is_known_historical_blob_fixture(
            env_fixture_sha, "tests/security/test_historical_secret_scan.py", 646, env_fixture_line
        ))



if __name__ == "__main__":
    unittest.main()
