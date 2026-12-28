#!/usr/bin/env python3
"""Avenize Brand Constitution v4 — brand-only runtime and release gate.

The canonical source is AVENIZE-BRAND-CONSTITUTION.md. This check validates
current brand expression and deliberately excludes hosting/deployment policy.
Historical retired wording is not an acceptance criterion.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")


def main() -> int:
    failures: list[str] = []
    constitution = read("AVENIZE-BRAND-CONSTITUTION.md")
    guidelines = read("Avenize-Brand-Guidelines.md")
    design = read("docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md")
    css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index = read("index.html")
    main_ts = read("src/main.tsx")

    required_tokens = {
        "--av-forest: #12372A": "forest",
        "--av-parchment: #F5F1E6": "parchment",
        "--av-obsidian: #101614": "obsidian",
        "--av-slate: #55615C": "slate",
        "--av-emerald: #0F7A55": "emerald",
        "--av-gold: #D9A21B": "gold",
    }
    for token, label in required_tokens.items():
        if token not in css:
            failures.append(f"runtime brand CSS is missing the {label} token ({token})")

    if "Your business, in clear view." not in constitution:
        failures.append("canonical brand constitution is missing the approved public tagline")
    if "Your business, in clear view." not in guidelines or "Your business, in clear view." not in design:
        failures.append("brand guidelines and design constitution must inherit the approved tagline")
    if not re.search(r'name=["\']description["\'][^>]*Your business, in clear view\.', index, re.IGNORECASE):
        failures.append("index.html description metadata must include the approved public tagline")
    if not re.search(r"--av-font-display:.*Fraunces.*Newsreader", css):
        failures.append("runtime CSS must define the Fraunces/Newsreader editorial display stack")
    if not re.search(r"--av-font-sans:.*Plus Jakarta Sans.*Inter", css):
        failures.append("runtime CSS must define the Plus Jakarta Sans/Inter interface stack")
    if not re.search(r"--av-font-mono:.*JetBrains Mono", css):
        failures.append("runtime CSS must define the JetBrains Mono technical stack")
    if "Your business, in clear view." not in index:
        failures.append("public HTML must expose the approved tagline")
    if "The Avenue for Business" in index:
        failures.append("retired slogan remains in public HTML metadata")
    if "Hanken Grotesk Variable" in css or "The Avenue for Business" in css:
        failures.append("retired font or slogan remains in canonical runtime brand CSS")
    if "Hanken Grotesk Variable" in app_css or "--av-primary: var(--av-forest)" not in app_css:
        failures.append("authenticated app theme must inherit v4 forest and must not restore Hanken")
    if "--av-surface: var(--av-parchment)" not in app_css or "--av-font-sans: \"Plus Jakarta Sans\", Inter" not in app_css:
        failures.append("authenticated app theme must inherit v4 parchment and interface typography")
    if "import './styles/avenize.css'" not in main_ts:
        failures.append("src/main.tsx must use the canonical stylesheet entrypoint")

    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
    prohibited = ("#8B5CF6", "#6366F1", "#CCFF00", "bg-purple-", "text-purple-", "border-purple-", "from-purple-", "via-purple-", "to-purple-", "bg-violet-", "text-violet-", "border-violet-", "from-violet-", "via-violet-", "to-violet-")
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.tsx")) + sorted(base.rglob("*.ts")):
            source = path.read_text(encoding="utf-8", errors="ignore")
            for token in prohibited:
                if token.lower() in source.lower():
                    failures.append(f"retired identity token {token} found in {path.relative_to(ROOT)}")

    print("=== Avenize Brand Constitution v4 gate ===")
    print("tagline: Your business, in clear view.")
    print("identity: lowercase text-first avenize wordmark")
    print("palette: forest / parchment / obsidian / slate / emerald / gold")
    print("typography: editorial display / interface sans / technical mono")
    print("scope: brand identity only; deployment policy is checked separately")
    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in sorted(set(failures)):
            print(f"  ✗ {failure}")
        return 1
    print("PASS: Avenize Brand Constitution v4 is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
