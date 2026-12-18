#!/usr/bin/env python3
"""Avenize brand constitution and production-route gate.

The gate enforces the approved Direction C wordmark-only identity while leaving
palette and permanent typeface decisions open until their formal review closes.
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
    try:
        return read(path)
    except OSError:
        return ""


def fail(message: str, failures: list[str]) -> None:
    failures.append(message)


def check_runtime_identity() -> list[str]:
    failures: list[str] = []
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
    prohibited = (
        "#8B5CF6", "#6366F1", "bg-purple-", "text-purple-", "border-purple-",
        "from-purple-", "via-purple-", "to-purple-", "bg-violet-", "text-violet-",
        "border-violet-", "from-violet-", "via-violet-", "to-violet-",
    )
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.tsx")) + sorted(base.rglob("*.ts")):
            source = path.read_text(encoding="utf-8", errors="ignore")
            for token in prohibited:
                if token.lower() in source.lower():
                    failures.append(f"retired runtime identity token {token} found in {path.relative_to(ROOT)}")
            if re.search(r"Google Sans|Geist(?: Sans| Mono)?", source, re.IGNORECASE):
                failures.append(f"unapproved runtime font reference found in {path.relative_to(ROOT)}")
    return sorted(set(failures))


def main() -> int:
    failures: list[str] = []
    try:
        package = json.loads(read("package.json"))
        vercel = json.loads(read("vercel.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read release configuration: {exc}")
        return 1

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand.css")
    runtime_brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")
    wordmark = read("src/components/AvenizeMark.tsx")
    motif = read("src/components/AvenizeMotif.tsx")
    constitution = read("AVENIZE-BRAND-CONSTITUTION.md")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    # Approved identity: wordmark-only, lowercase and no standalone Avenize symbol.
    if "avenize-wordmark" not in wordmark or "<svg" in wordmark or not re.search(r">\s*avenize\s*<", wordmark, re.IGNORECASE):
        fail("AvenizeMark must render the lowercase wordmark only, without a standalone symbol", failures)
    if "Direction C" not in constitution or "The Home of Human Progress" not in constitution:
        fail("brand constitution must record approved Direction C and the brand platform", failures)
    if "AvenizeMotif" not in motif or "av-motif__tracks" not in motif:
        fail("the connected pathway motif component is missing its track system", failures)
    if ".avenize-wordmark" not in brand_css or ".av-motif" not in brand_css:
        fail("canonical brand tokens must include wordmark and motif styling", failures)
    if "prefers-reduced-motion" not in brand_css:
        fail("brand motifs must respect reduced-motion preferences", failures)

    for phrase in (
        "The Home of Human Progress",
        "Make More Possible",
        "See more. Understand more. Achieve more.",
        "Business Operating System",
    ):
        if phrase not in index_html:
            fail(f"index.html must expose approved brand metadata: {phrase}", failures)

    # Check semantic token availability, not an unapproved hard-coded palette.
    for token in ("--av-primary:", "--av-surface:", "--av-surface-elevated:", "--av-text:", "--av-border:", "--av-font-sans:"):
        if token not in brand_css:
            fail(f"canonical brand token file is missing {token}", failures)
    if "The Home of Human Progress" not in index_html:
        fail("index.html must expose the approved brand platform", failures)

    for path, source in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand.css": brand_css,
        "src/styles/avenize-brand-final.css": runtime_brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", source, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if (
        'import "../index.css"' not in css_entry
        or 'import "./avenize-brand-final.css"' not in css_entry
        or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-brand-final.css"')
    ):
        fail("canonical stylesheet entrypoint must load index.css before runtime overrides", failures)

    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        fail("vercel.json must set git.deploymentEnabled=false", failures)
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
    print("brand platform: The Home of Human Progress")
    print("logo: lowercase wordmark only — Direction C")
    print("palette: semantic tokens; palette approval remains open")
    print("motifs: connected pathways; reduced-motion aware")
    print("production route: Cloudflare; Vercel Git deployments disabled")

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
