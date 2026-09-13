#!/usr/bin/env python3
"""Avenize Design & Brand Constitution v2 — zero-violation gate.

Unlike the legacy drift checker, this gate never treats historical debt as
acceptable. A non-zero finding fails CI.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SCAN_DIRS = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
EXTENSIONS = {".tsx", ".jsx", ".ts", ".js"}

HEX = re.compile(r"#[0-9a-fA-F]{3,8}\b")
RGB = re.compile(r"\b(?:rgb|rgba|hsl|hsla)\s*\(")
FORBIDDEN_COLOR = re.compile(r"\b(?:from|via|to|bg|text|border|ring|decoration|outline|shadow)-(?:blue|indigo|violet|purple)-\d{2,3}\b")
ARBITRARY_TAILWIND = re.compile(r"(?:^|[\s\"'`])(?:m|mt|mr|mb|ml|mx|my|p|pt|pr|pb|pl|px|py|gap|space-[xy]|w|h|top|right|bottom|left|rounded)-\[\d+(?:\.\d+)?(?:px|rem|em)\]")
NATIVE_DIALOG = re.compile(r"\b(?:window\.)?(?:alert|confirm|prompt)\s*\(")
ANTI_SLOP = re.compile(r"\banimate-(?:bounce|spin|ping)\b|(?:from|via|to)-purple-\d{2,3}|\b(?:bg|text|border)-purple-\d{2,3}\b")

TOKEN_FILE_PARTS = ("avenize-brand.css", "theme.css", "tokens.css")


def files():
    for directory in SCAN_DIRS:
        if not directory.exists():
            continue
        yield from (p for p in directory.rglob("*") if p.is_file() and p.suffix in EXTENSIONS)


def is_token_file(path: Path) -> bool:
    return any(part in path.name.lower() for part in TOKEN_FILE_PARTS)


def findings_for(path: Path):
    if is_token_file(path):
        return []
    text = path.read_text(encoding="utf-8", errors="ignore")
    findings = []
    for label, pattern in (("hard-coded hex", HEX), ("hard-coded rgb/hsl", RGB),
                           ("legacy color utility", FORBIDDEN_COLOR),
                           ("arbitrary layout token", ARBITRARY_TAILWIND),
                           ("native browser dialog", NATIVE_DIALOG),
                           ("anti-slop animation/color", ANTI_SLOP)):
        for match in pattern.finditer(text):
            line = text.count("\n", 0, match.start()) + 1
            findings.append((line, label, match.group(0)))
    return findings


def logo_contract():
    mark = ROOT / "src/components/AvenizeMark.tsx"
    failures = []
    if not mark.exists():
        return ["missing canonical src/components/AvenizeMark.tsx"]
    text = mark.read_text(encoding="utf-8", errors="ignore")
    if "<svg" not in text or "currentColor" not in text:
        failures.append("AvenizeMark must be an SVG using currentColor")
    for required in (ROOT / "src/components/Shell.tsx", ROOT / "src/pages/Login.tsx"):
        if not required.exists():
            failures.append(f"required brand surface missing: {required.relative_to(ROOT)}")
            continue
        content = required.read_text(encoding="utf-8", errors="ignore")
        if "AvenizeMark" not in content:
            failures.append(f"{required.relative_to(ROOT)} does not use canonical AvenizeMark")
    return failures


def main():
    total = 0
    print("=== Avenize Design & Brand Constitution v2 — ZERO DRIFT ===")
    for path in sorted(files()):
        findings = findings_for(path)
        for line, kind, value in findings:
            total += 1
            print(f"✗ {path.relative_to(ROOT)}:{line}: {kind}: {value}")
    logo_failures = logo_contract()
    for failure in logo_failures:
        total += 1
        print(f"✗ BRAND: {failure}")
    print(f"Findings: {total}")
    if total:
        print("FAIL: current source is not 100% constitution-compliant.")
        print("Historical baselines do not waive current violations.")
        return 1
    print("PASS: 100% design + brand constitution compliance.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
