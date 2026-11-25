#!/usr/bin/env python3
"""Regression test for per-ref concurrency isolation in the Rust workflow."""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "rust-core.yml"


class RustCoreWorkflowConcurrencyTests(unittest.TestCase):
    def test_concurrency_group_interpolates_the_github_ref(self):
        source = WORKFLOW.read_text(encoding="utf-8")
        match = re.search(r"(?m)^  group:\s*(.*?)\s*$", source)

        self.assertIsNotNone(match, "workflow must define a concurrency group")
        self.assertEqual(
            match.group(1),
            "avenize-rust-core-${{ github.ref }}",
            "each branch/ref must receive its own concurrency group",
        )
        self.assertNotIn(r"\${{", match.group(1))


if __name__ == "__main__":
    unittest.main()
