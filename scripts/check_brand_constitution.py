#!/usr/bin/env python3
"""Avenize Brand Constitution — enforce the approved public identity.

The gate checks the shipped runtime identity, canonical stylesheet order,
brand tokens and public brand line. Hosting/deployment policy is validated by
deployment-specific gates, not by the brand constitution.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")


def fail(message: str, failures: list[str]) -> None:
    failures.append(message)


def check_runtime_identity() -> list[str]:
    failures: list[str] = []
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
    prohibited = ("#8B5CF6", "#6366F1", "bg-purple-", "text-purple-", "border-purple-", "from-purple-", "via-purple-", "to-purple-", "bg-violet-", "text-violet-", "border-violet-", "from-violet-", "via-violet-", "to-violet-")
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.tsx")) + sorted(base.rglob("*.ts")):
            source = path.read_text(encoding="utf-8", errors="ignore")
            for token in prohibited:
                if token.lower() in source.lower():
                    failures.append(f"retired runtime identity token {token} found in {path.relative_to(ROOT)}")
            if re.search(r"Google Sans|Geist(?: Sans| Mono)?", source, re.IGNORECASE):
                failures.append(f"retired Google Sans/Geist runtime reference found in {path.relative_to(ROOT)}")
    return sorted(set(failures))


def main() -> int:
    failures: list[str] = []
    try:
        import json
        package = json.loads(read("package.json"))
    except (OSError, ValueError) as exc:
        print(f"ERROR: cannot read package.json: {exc}")
        return 1

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")

    if package.get("dependencies", {}).get("@fontsource-variable/hanken-grotesk") != "5.3.0":
        fail("package.json must pin the self-hosted Hanken Grotesk Variable font to 5.3.0", failures)
    if "@fontsource-variable/hanken-grotesk/wght.css" not in main_ts:
        fail("src/main.tsx must load the self-hosted Hanken Grotesk Variable font", failures)
    if "--av-font-sans:" not in brand_css or "Hanken Grotesk Variable" not in brand_css:
        fail("canonical brand CSS must define Hanken Grotesk Variable as --av-font-sans", failures)

    for path, source in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", source, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    if "Your business, in clear view." not in index_html:
        fail("index.html must expose the approved public brand line: Your business, in clear view.", failures)
    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)

    required_css_fragments = [
        "--av-primary: #12372A",
        "--av-surface: #F5F1E6",
        "--av-text: #101614",
        "--av-text-muted: #55615C",
        "--av-success: #0F7A55",
        "--av-accent: #0F7A55",
        "--av-gradient: none",
        "--av-atmosphere: none",
        "--av-glass-blur: 0px",
        "backdrop-filter: none",
    ]
    for fragment in required_css_fragments:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing approved identity rule: {fragment}", failures)
        if fragment.startswith(("--av-primary:", "--av-surface:", "--av-text:")) and fragment not in app_css:
            fail(f"authenticated app brand CSS missing approved identity token: {fragment}", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    base_import = 'import "../index.css"'
    brand_import = 'import "./avenize-brand-final.css"'
    if base_import not in css_entry or brand_import not in css_entry or css_entry.find(base_import) > css_entry.find(brand_import):
        fail("canonical stylesheet entrypoint must load index.css before runtime overrides", failures)

    failures.extend(check_runtime_identity())

    print("=== Avenize Brand Constitution gate ===")
    print("brand line: Your business, in clear view.")
    print("category: The Business Operating System")
    print("palette: forest #12372A · parchment #F5F1E6 · obsidian #101614")
    print("supporting colours: slate #55615C · emerald #0F7A55 · gold #D9A21B (highlights only)")
    print("typeface: Hanken Grotesk Variable (self-hosted)")
    print("visual identity: human, clear, forest-led, parchment-grounded")

    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1

    print("PASS: Avenize Brand Constitution is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
