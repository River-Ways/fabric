#!/usr/bin/env python3
"""Negative controls proving the Avenize Constitution gate rejects regressions."""
from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location("brand_gate", ROOT / "scripts/check_brand_constitution.py")
assert SPEC and SPEC.loader
GATE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GATE)

BASE_TOKEN_CSS = """\n""".join([
    '--av-color-obsidian: #101311;',
    '--av-color-midnight-slate: #191F1C;',
    '--av-color-parchment: #F1EBDD;',
    '--av-color-electric-emerald: #19D889;',
    '--av-color-solar-gold: #E6B957;',
    '--av-font-display: "Newsreader";',
    '--av-font-sans: "Plus Jakarta Sans";',
    '--av-font-mono: "JetBrains Mono";',
    ':focus-visible { outline: 2px solid var(--av-color-electric-emerald); }',
    '@media (prefers-reduced-motion: reduce) { * { transition-duration: 0.01ms !important; } }',
])

def write(root: Path, name: str, value: str) -> None:
    path = root / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")

def fixture(root: Path) -> None:
    write(root, "AVENIZE-CONSTITUTION.md", "\n".join([
        "Lagos Kinetic Engine", "Colour constitution", "Typography constitution",
        "Component law", "Signature verification seal", "Engineering enforcement",
        "Definition of done", "FIX → VERIFY → INDEPENDENT VALIDATE → CERTIFY → CLOSE",
    ]))
    write(root, "src/main.tsx", "import './styles/avenize.css'")
    write(root, "src/styles/avenize.css", '@import "./avenize-constitution.css";')
    write(root, "src/styles/avenize-constitution.css", BASE_TOKEN_CSS)
    write(root, "src/pages/probe.tsx", "export const Probe = true")
    write(root, "src/components/probe.tsx", "export const Probe = true")
    write(root, "src/lib/probe.ts", "export const Probe = true")
    write(root, "src/hooks/probe.ts", "export const Probe = true")
    write(root, "package.json", json.dumps({"scripts":{"deploy":"npm run deploy:cloudflare"}}))
    write(root, "vercel.json", json.dumps({"git":{"deploymentEnabled":False},"github":{"autoAlias":False}}))
    write(root, "wrangler.jsonc", '{"name": "avenize", "main": "./cloudflare/worker.ts"}')
    write(root, "index.html", "The Home of Human Progress")

def run_gate(root: Path) -> int:
    GATE.ROOT = root
    with contextlib.redirect_stdout(io.StringIO()):
        return GATE.main()

def expect_rejected(label: str, mutate) -> None:
    with tempfile.TemporaryDirectory(prefix="avenize-constitution-negative-") as tmp:
        root = Path(tmp)
        fixture(root)
        mutate(root)
        if run_gate(root) == 0:
            raise SystemExit(f"FAIL negative control was accepted: {label}")
        print(f"PASS rejected regression: {label}")

def main() -> int:
    with tempfile.TemporaryDirectory(prefix="avenize-constitution-positive-") as tmp:
        root = Path(tmp)
        fixture(root)
        if run_gate(root) != 0:
            raise SystemExit("FAIL clean constitution fixture was rejected")
        print("PASS clean constitution fixture")

    expect_rejected("duplicate canonical palette token", lambda r: write(
        r, "src/styles/rogue.css", ":root { --av-color-obsidian: #000000; }"))
    expect_rejected("retired runtime font", lambda r: write(
        r, "src/pages/probe.tsx", "const font = 'Hanken Grotesk'"))
    expect_rejected("reintroduced retired constitution", lambda r: write(
        r, "AVENIZE-DESIGN-CONSTITUTION.md", "obsolete"))
    expect_rejected("missing focus-visible rule", lambda r: write(
        r, "src/styles/avenize-constitution.css", BASE_TOKEN_CSS.replace(":focus-visible", ":focus")))
    expect_rejected("missing reduced-motion rule", lambda r: write(
        r, "src/styles/avenize-constitution.css", BASE_TOKEN_CSS.replace("@media (prefers-reduced-motion: reduce)", "@media all")))
    expect_rejected("token stylesheet not imported last", lambda r: write(
        r, "src/styles/avenize.css", '@import "./legacy.css";'))
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
