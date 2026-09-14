#!/usr/bin/env python3
"""Deterministic high-signal checks for browser storage and mass assignment."""
from __future__ import annotations

import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDED = {"node_modules", ".git", "dist", "coverage", ".next", ".local-audit"}
TEXT_EXTS = {".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs"}


def tracked_sources() -> list[Path]:
    raw = subprocess.check_output(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, text=True)
    return [ROOT / item for item in raw.splitlines() if Path(item).suffix.lower() in TEXT_EXTS and not any(part in EXCLUDED for part in Path(item).parts)]


def main() -> int:
    failures: list[str] = []
    browser_storage_key = re.compile(
        r"(?:localStorage|sessionStorage)\.(?:setItem|getItem|removeItem)\(\s*['\"][^'\"]*(?:token|secret|password|api[_-]?key|service[_-]?role|private[_-]?key|authorization|refresh)[^'\"]*['\"]",
        re.I,
    )
    browser_storage_sensitive_value = re.compile(
        r"(?:localStorage|sessionStorage)\.setItem\(\s*[^,]+,\s*(?:[^\n;]*(?:access[_-]?token|refresh[_-]?token|authorization|service[_-]?role|secret|password|private[_-]?key)[^\n;]*)\)",
        re.I,
    )
    privileged_vite = re.compile(r"VITE_[A-Z0-9_]*(?:SERVICE_ROLE|SECRET|PRIVATE[_-]?KEY|PASSWORD|API[_-]?KEY)", re.I)
    dynamic_write = re.compile(
        r"\.(?:insert|update|upsert)\(\s*(?:body|requestBody|payload|req\.body|input|data)\b",
        re.I,
    )
    spread_write = re.compile(
        r"\.(?:insert|update|upsert)\(\s*\{(?:(?!\}\s*\)).){0,1600}\.\.\.\s*(?:body|requestBody|payload|req\.body|input|data)\b",
        re.I | re.S,
    )

    for path in tracked_sources():
        source = path.read_text(encoding="utf-8", errors="ignore")
        rel = str(path.relative_to(ROOT))
        if browser_storage_key.search(source) or browser_storage_sensitive_value.search(source):
            failures.append(f"sensitive browser storage usage in {rel}")
        if rel.startswith("src/") and privileged_vite.search(source):
            failures.append(f"privileged VITE environment reference in {rel}")
        if dynamic_write.search(source) or spread_write.search(source):
            failures.append(f"unallowlisted request-object database write in {rel}")

    if failures:
        print("SECURITY SURFACE AUDIT: FAIL")
        for failure in failures:
            print(f"- {failure}")
        return 1

    print(f"SECURITY SURFACE AUDIT: PASS ({len(tracked_sources())} tracked source files checked)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
