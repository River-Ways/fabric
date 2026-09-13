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

# Only inspect literal styling contexts. Business constants, chart datasets,
# API payloads and other non-rendering values are not themselves a UI violation.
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


def styling_text(text: str) -> str:
    """Return source fragments that can directly control rendered styling."""
    fragments = []
    for match in STYLE_CONTEXT.finditer(text):
        start = match.start()
        end = text.find("\n", start)
        if end == -1:
            end = len(text)
        # Include a generous same-line window so JSX/template expressions and
        # object literals remain visible to the colour/layout checks.
        fragments.append(text[max(0, start - 20): min(len(text), end)])
    return "\n".join(fragments)


def findings_for(path: Path):
    if is_token_file(path):
        return []
    text = path.read_text(encoding="utf-8", errors="ignore")
    render_text = styling_text(text)
    findings = []
    checks = (
        ("hard-coded hex", HEX, render_text),
        ("hard-coded rgb/hsl", RGB, render_text),
        ("legacy color utility", FORBIDDEN_COLOR, render_text),
        ("arbitrary layout token", ARBITRARY_TAILWIND, render_text),
        ("anti-slop animation/color", DECORATIVE_ANIMATION, render_text),
        ("native browser dialog", NATIVE_DIALOG, text),
    )
    for label, pattern, source in checks:
        for match in pattern.finditer(source):
            value = match.group(0)
            # Resolve approximate source line using the first occurrence of the
            # matched value. Exact duplicate values are not material to the gate.
            line = text.count("\n", 0, text.find(value)) + 1 if value in text else 1
            findings.append((line, label, value))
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
