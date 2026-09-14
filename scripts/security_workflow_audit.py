#!/usr/bin/env python3
"""Fail-closed checks for GitHub Actions privilege boundaries."""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORKFLOWS = ROOT / '.github' / 'workflows'


def main() -> int:
    failures: list[str] = []
    for path in sorted(WORKFLOWS.glob('*.y*ml')):
        source = path.read_text(encoding='utf-8', errors='ignore')
        # A workflow that executes attacker-controlled PR changes must not have
        # repository/provider secrets available. Use workflow_run/dispatch for
        # privileged post-review deployment work instead.
        if re.search(r'^\s*pull_request\s*:', source, re.M) and re.search(r'\bsecrets\.', source):
            failures.append(f'{path}: pull_request workflow references secrets')
        if re.search(r'^\s*pull_request_target\s*:', source, re.M):
            failures.append(f'{path}: pull_request_target is prohibited for Avenize privileged workflows')

        # Every workflow must declare an explicit top-level permission boundary.
        if not re.search(r'^permissions:\s*$', source, re.M):
            failures.append(f'{path}: missing explicit top-level permissions block')

    if failures:
        print('SECURITY WORKFLOW AUDIT: FAIL')
        print('\n'.join(f'- {item}' for item in failures))
        return 1
    print(f'SECURITY WORKFLOW AUDIT: PASS ({len(list(WORKFLOWS.glob("*.y*ml")))} workflows checked)')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
