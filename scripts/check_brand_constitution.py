#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v3 Avenize identity:
- the public brand line: Your business, in clear view.
- Fraunces / Plus Jakarta Sans / JetBrains Mono typography
- neutral-first brand treatment
- no purple/violet AI identity treatment in the canonical layer
- Cloudflare as the production serving path
- Vercel Preview deployments enabled; main Production deployments disabled

It deliberately checks effective brand files instead of historical design notes
or agent skills, which may contain retired references for provenance.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")


def read_if_exists(path: str) -> str:
    """Read an optional file.

    Production promotion moved to Cloudflare Workers Builds, so the manual
    PROMOTE workflow may legitimately be absent. When it is present it is still
    validated, but its absence must not crash the gate.
    """
    try:
        return read(path)
    except OSError:
        return ""


def fail(message: str, failures: list[str]) -> None:
    failures.append(message)


def check_runtime_identity() -> list[str]:
    """Scan shipped application source for retired visual identity patterns."""
    failures: list[str] = []
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
    prohibited = ("#8B5CF6", "#6366F1", "bg-purple-", "text-purple-", "border-purple-", "from-purple-", "via-purple-", "to-purple-", "bg-violet-", "text-violet-", "border-violet-", "from-violet-", "via-violet-", "to-violet-")
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.tsx")) + sorted(base.rglob("*.ts")):
            text = path.read_text(encoding="utf-8", errors="ignore")
            for token in prohibited:
                if token.lower() in text.lower():
                    failures.append(f"retired runtime identity token {token} found in {path.relative_to(ROOT)}")
            if re.search(r"Hanken Grotesk|Google Sans|Geist(?: Sans| Mono)?", text, re.IGNORECASE):
                failures.append(f"retired Hanken/Google Sans/Geist runtime reference found in {path.relative_to(ROOT)}")
    return sorted(set(failures))


def main() -> int:
    failures: list[str] = []

    try:
        package = json.loads(read("package.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read package.json: {exc}")
        return 1

    try:
        vercel = json.loads(read("vercel.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read vercel.json: {exc}")
        return 1

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    deps = package.get("dependencies", {})
    if deps.get("@fontsource-variable/fraunces") != "5.3.2" or deps.get("@fontsource-variable/plus-jakarta-sans") != "5.3.1" or deps.get("@fontsource-variable/jetbrains-mono") != "5.3.1":
        fail("package.json must pin the approved Fraunces, Plus Jakarta Sans and JetBrains Mono variable fonts", failures)
    if any(path not in main_ts for path in ("@fontsource-variable/fraunces/wght.css", "@fontsource-variable/plus-jakarta-sans/wght.css", "@fontsource-variable/jetbrains-mono/wght.css")):
        fail("src/main.tsx must load the three approved self-hosted variable fonts", failures)
    if "--av-font-sans:" not in brand_css or "Plus Jakarta Sans Variable" not in brand_css or "--av-font-display:" not in brand_css or "Fraunces Variable" not in brand_css or "--av-font-mono:" not in brand_css or "JetBrains Mono Variable" not in brand_css:
        fail("the canonical brand CSS must define Plus Jakarta Sans, Fraunces and JetBrains Mono font tokens", failures)
    for path, text in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", text, re.IGNORECASE):
            fail(f"retired Hanken/Google Sans/Geist runtime reference found in {path}", failures)

    if "Your business, in clear view." not in index_html:
        fail("index.html must expose the public brand line: Your business, in clear view.", failures)
    if "The Home of Human Progress" in index_html:
        fail("The Home of Human Progress is internal ambition only and must not appear in public metadata", failures)
    if "the avenue for business" in index_html.lower():
        fail("The Avenue for Business is retired wording and must not appear in public metadata", failures)
    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)

    required_css_fragments = [
        "--av-primary: #12372A",
        "--av-surface: #F5F1E6",
        "--av-surface-2: #E7EBE2",
        "--av-gradient: none",
        "--av-atmosphere: none",
        "--av-glass-blur: 0px",
        "backdrop-filter: none",
    ]
    for fragment in required_css_fragments:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing required neutral-first rule: {fragment}", failures)
    for retired in ("#8B5CF6", "#6366F1", "from-purple-", "via-purple-", "to-purple-"):
        if retired.lower() in brand_css.lower() or retired.lower() in app_css.lower():
            fail(f"retired AI/gradient identity token remains in canonical app brand CSS: {retired}", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if 'import "../index.css"' not in css_entry or 'import "./avenize-brand-final.css"' not in css_entry or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-brand-final.css"'):
        fail("the canonical stylesheet entrypoint must load index.css before runtime overrides", failures)

    if vercel.get("git", {}).get("deploymentEnabled") != {"main": False}:
        fail("vercel.json must enable Preview deployments while disabling main Production deployments", failures)
    if "ignoreCommand" in vercel:
        fail("vercel.json must not globally suppress Git Preview deployments", failures)
    if vercel.get("github", {}).get("autoAlias") is not False:
        fail("vercel.json must set github.autoAlias=false", failures)
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        fail("package.json deploy script must target Cloudflare", failures)
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must keep the canonical Avenize Worker entrypoint", failures)
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain restricted to main + PROMOTE", failures)

    print("=== Avenize Brand Constitution gate ===")
    print("public brand line: Your business, in clear view.")
    print("internal ambition: excluded from public metadata")
    print("typeface: Fraunces + Plus Jakarta Sans + JetBrains Mono (self-hosted)")
    print("visual identity: forest green-led, human, connected progress")
    print("production route: Cloudflare; Vercel Preview enabled; main Production disabled")

    failures.extend(check_runtime_identity())

    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1

    print("PASS: Avenize Brand Constitution is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
