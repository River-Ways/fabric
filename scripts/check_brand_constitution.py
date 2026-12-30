#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v3 Avenize identity:
- Your business, in clear view.
- Hanken Grotesk Variable typography
- forest-green and parchment brand treatment
- no purple/violet AI identity treatment in the canonical layer
- Vercel as the selected hosting/deployment target
- Vercel Preview is the default deploy; Production promotion is manually guarded
- Cloudflare Worker remains the legacy current origin/rollback path until approved cutover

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

    The Cloudflare Worker is retained as a legacy current-origin/rollback path.
    Its manual PROMOTE workflow may legitimately be absent; Vercel is the selected
    deployment target. When the legacy workflow is present, validate it safely.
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
            if re.search(r"Google Sans|Geist(?: Sans| Mono)?", text, re.IGNORECASE):
                failures.append(f"retired Google Sans/Geist runtime reference found in {path.relative_to(ROOT)}")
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
    production_guard = read_if_exists("scripts/guarded-vercel-production-deploy.mjs")

    deps = package.get("dependencies", {})
    if deps.get("@fontsource-variable/hanken-grotesk") != "5.3.0":
        fail("package.json must pin @fontsource-variable/hanken-grotesk to 5.3.0", failures)
    if "@fontsource-variable/hanken-grotesk/wght.css" not in main_ts:
        fail("src/main.tsx must load the self-hosted Hanken Grotesk Variable font", failures)
    if "--av-font-sans:" not in brand_css or "Hanken Grotesk Variable" not in brand_css:
        fail("the canonical brand CSS must define Hanken Grotesk Variable as --av-font-sans", failures)
    for path, text in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", text, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    if "Your business, in clear view." not in index_html:
        fail("index.html must expose the canonical brand line: Your business, in clear view.", failures)
    if "The Avenue for Business" in index_html:
        fail("index.html must not publish the retired brand line: The Avenue for Business", failures)
    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)

    required_css_fragments = [
        "--av-primary: #12372A",
        "--av-surface: #F5F1E6",
        "--av-surface-2: #EEE8D9",
        "--av-text: #101614",
        "--av-text-secondary: #55615C",
        "--av-accent: #0F7A55",
        "--av-highlight: #D9A21B",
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

    deployment_enabled = vercel.get("git", {}).get("deploymentEnabled")
    if not isinstance(deployment_enabled, dict) or deployment_enabled.get("main") is not False:
        fail("vercel.json must keep main production deployment disabled while allowing isolated Preview deployments", failures)
    if vercel.get("ignoreCommand") != "node scripts/vercel-ignore-command.mjs":
        fail("vercel.json must use the fail-closed Vercel Preview ignore command", failures)
    if vercel.get("github", {}).get("autoAlias") is not False:
        fail("vercel.json must set github.autoAlias=false", failures)
    scripts = package.get("scripts", {})
    if scripts.get("deploy") != "npm run deploy:vercel:preview":
        fail("package.json default deploy script must target Vercel Preview", failures)
    if not scripts.get("deploy:vercel:preview", "").startswith("vercel build"):
        fail("package.json must provide an explicit Vercel Preview build/deploy command", failures)
    if not scripts.get("deploy:cloudflare", "").endswith("wrangler.jsonc"):
        fail("the legacy Cloudflare deploy command must remain explicit and available for controlled rollback", failures)
    if not production_guard or "AVENIZE_PRODUCTION_RELEASE_APPROVED" not in production_guard or "AVENIZE_VERCEL_PREVIEW_EVIDENCE" not in production_guard or "AVENIZE_APPROVED_RELEASE_SHA" not in production_guard or "AVENIZE_VERCEL_PREVIEW_EVIDENCE" not in production_guard or "AVENIZE_APPROVED_RELEASE_SHA" not in production_guard or "AVENIZE_PRODUCTION_EVIDENCE" not in production_guard or "AVENIZE_SECURITY_HEADERS_EVIDENCE" not in production_guard or "branch.stdout.trim() !== 'main'" not in production_guard or "status.stdout.trim() !== ''" not in production_guard or "head.stdout.trim().toLowerCase() !== approvedSha.toLowerCase()" not in production_guard:
        fail("Vercel Production promotion must require explicit approval, independent evidence and the main branch", failures)
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must retain the legacy Avenize Worker rollback entrypoint", failures)
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("legacy Cloudflare rollback promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("legacy Cloudflare promotion must remain restricted to main + PROMOTE", failures)

    print("=== Avenize Brand Constitution gate ===")
    print("brand: Your business, in clear view.")
    print("typeface: Hanken Grotesk Variable (self-hosted)")
    print("visual identity: forest green, parchment, obsidian, semantic accents; human, non-AI")
    print("deployment boundary: Vercel Preview default; Production manual/guarded; Cloudflare Worker retained as legacy origin until approved cutover")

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
