#!/usr/bin/env python3
"""Guard the production E2E harness against mutating reusable customer accounts."""
from __future__ import annotations

import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "e2e-production.sh"


class ProductionE2ESafetyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = SCRIPT.read_text(encoding="utf-8")

    def test_script_has_valid_bash_syntax(self) -> None:
        subprocess.run(["bash", "-n", str(SCRIPT)], check=True, capture_output=True, text=True)

    def test_cleanup_deletes_business_only_for_a_disposable_user(self) -> None:
        cleanup = self.source.split("cleanup(){", 1)[1].split("\n}", 1)[0]
        self.assertRegex(
            cleanup,
            re.compile(
                r'if \[ -n "\$DISPOSABLE_USER" \] && '
                r'\[ -n "\$BUSINESS_ID" \] && \[ -n "\$SERVICE_KEY" \]; then'
            ),
        )

    def test_crm_task_and_calendar_writes_are_inside_disposable_guard(self) -> None:
        start = self.source.index(
            '    if [ -n "$DISPOSABLE_USER" ]; then\n'
            '      CONTACT=$(rest POST "contacts"'
        )
        end = self.source.index(
            '    fi\n  fi\n  for SPEC in \'my_payment_request|{}\'',
            start,
        )
        guarded = self.source[start:end]
        for operation in (
            'rest POST "contacts"',
            'rest POST "deals"',
            'rest POST "tasks"',
            'rest POST "events"',
        ):
            with self.subTest(operation=operation):
                self.assertIn(operation, guarded)

    def test_checkout_initialization_is_inside_disposable_guard(self) -> None:
        start = self.source.index(
            '  if [ -n "$DISPOSABLE_USER" ]; then\n'
            '    IFS=\',\' read -r -a E2E_CURRENCIES'
        )
        end = self.source.index('\n  fi\nfi\nprintf', start)
        guarded = self.source[start:end]
        self.assertIn('action\\\\":\\\\\"createCheckout', guarded)


if __name__ == "__main__":
    unittest.main()
