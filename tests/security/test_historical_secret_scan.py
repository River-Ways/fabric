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

    def commit_file(self, content: str | bytes) -> None:
        if isinstance(content, bytes):
            (self.repo / "fixture.txt").write_bytes(content)
        else:
            (self.repo / "fixture.txt").write_text(content, encoding="utf-8")
        subprocess.run(["git", "add", "fixture.txt"], cwd=self.repo, check=True)
        subprocess.run(["git", "commit", "-qm", "fixture"], cwd=self.repo, check=True)

    def test_aws_key_pattern_rejects_embedded_base64_like_substrings(self) -> None:
        aws_pattern = next(pattern for pattern in AUDIT.SECRET_PATTERNS if "AKIA" in pattern.pattern)
        # Vendored Tesseract WASM glue contains these random uppercase sequences.
        self.assertIsNone(aws_pattern.search("A4gEDYCACA5IRQMAQsgDiAMK" + "AKIA" + "TYCACAMLQCQAUEBRgRAIB"))
        aws_key = "AKIA" + "1234567890ABCDEF"
        self.assertIsNotNone(aws_pattern.search(f'"{aws_key}"'))

    def test_secret_match_diagnostics_redact_the_middle(self) -> None:
        self.assertEqual(AUDIT.redact_secret_match("AKIA" + "1234567890ABCDEF"), "AKIA" + ("*" * 12) + "CDEF")

    def test_historical_context_masks_secret_values(self) -> None:
        aws_key = "AKIA" + "1234567890ABCDEF"
        context = AUDIT.redact_secret_line(f"AWS_ACCESS_KEY_ID={aws_key}")
        self.assertNotIn(aws_key, context)
        self.assertIn("[REDACTED]", context)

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


if __name__ == "__main__":
    unittest.main()
