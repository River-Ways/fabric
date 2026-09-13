#!/usr/bin/env python3
"""Avenize Design & Brand Constitution v2 — zero-violation gate.

The gate checks rendered UI styling and interaction surfaces, not arbitrary
business/data constants. A finding is still release-blocking; there is no
historical baseline waiver.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SCAN_DIRS = [ROOT / "src/pages", ROOT / "src/components"]
EXTENSIONS = {".tsx", ".jsx", ".ts", ".js"}

HEX = re.compile(r"#[0-9a-fA-F]{3,8}\b")
RGB = re.compile(r"\b(?:rgb|rgba|hsl|hsla)\s*\(")
FORBIDDEN_COLOR = re.compile(r"\b(?:from|via|to|bg|text|border|ring|decoration|outline|shadow)-(?:blue|indigo|violet|purple)-\d{2,3}\b")
ARBITRARY_TAILWIND = re.compile(r"(?:^|[\s\"'`])(?:m|mt|mr|mb|ml|mx|my|p|pt|pr|pb|pl|px|py|gap|space-[xy]|w|h|top|right|bottom|left|rounded)-\[\d+(?:\.\d+)?(?:px|rem|em)\]")
NATIVE_DIALOG = re.compile(r"\b(?:window\.)?(?:alert|confirm|prompt)\s*\(")
DECORATIVE_ANIMATION = re.compile(r"\banimate-(?:bounce|ping)\b|(?:from|via|to)-purple-\d{2,3}|\b(?:bg|text|border)-purple-\d{2,3}\b")

STYLE_CONTEXT = re.compile(
    r"(?:className|class|style|color|backgroundColor|borderColor|fill|stroke|boxShadow|outlineColor)\s*(?:=|:)"
)
TOKEN_FILE_PARTS = ("avenize-brand.css", "theme.css", "tokens.css")


def files():
    for directory in SCAN_DIRS:
        if not directory.exists():
            continue
        yield from (p for p in directory.rglob("*") if p.is_file() and p.suffix in EXTENSIONS)


def is_token_file(path: Path) -> bool:
    return any(part in path.name.lower() for part in TOKEN_FILE_PARTS)


def styling_lines(text: str):
    """Return each source line that contains a direct styling context once."""
    lines = text.splitlines()
    selected = []
    for index, line in enumerate(lines, start=1):
        if STYLE_CONTEXT.search(line):
            selected.append((index, line))
    return selected


def findings_for(path: Path):
    if is_token_file(path):
        return []
    text = path.read_text(encoding="utf-8", errors="ignore")
    findings = []
    for line_no, line in styling_lines(text):
        checks = (
            ("hard-coded hex", HEX),
            ("hard-coded rgb/hsl", RGB),
            ("legacy color utility", FORBIDDEN_COLOR),
            ("arbitrary layout token", ARBITRARY_TAILWIND),
            ("anti-slop animation/color", DECORATIVE_ANIMATION),
        )
        seen = set()
        for label, pattern in checks:
            for match in pattern.finditer(line):
                value = match.group(0)
                key = (line_no, label, value)
                if key not in seen:
                    seen.add(key)
                    findings.append(key)
    for line_no, line in enumerate(text.splitlines(), start=1):
        for match in NATIVE_DIALOG.finditer(line):
            findings.append((line_no, "native browser dialog", match.group(0)))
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
        print("FAIL: current rendered UI source is not 100% constitution-compliant.")
        print("Historical baselines do not waive current violations.")
        return 1
    print("PASS: 100% design + brand constitution compliance.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
