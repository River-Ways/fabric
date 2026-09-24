#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v3 Avenize identity:
- The Avenue for Business
- Geist typography
- neutral-first brand treatment
- no purple/violet AI identity treatment in the canonical layer
- Cloudflare as the production serving path
- Vercel Git deployments disabled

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
            if re.search(r"Google Sans", text, re.IGNORECASE):
                failures.append(f"retired Google Sans runtime reference found in {path.relative_to(ROOT)}")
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
    brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    # Typography: Geist is the only Avenize family in the effective runtime layer.
    deps = package.get("dependencies", {})
    if deps.get("@fontsource-variable/geist") != "5.3.0":
        fail("package.json must pin @fontsource-variable/geist to 5.3.0", failures)
    if "@fontsource-variable/geist/wght.css" not in main_ts:
        fail("src/main.tsx must load the self-hosted Geist variable font", failures)
    if "--av-font-sans:" not in brand_css or "Geist Variable" not in brand_css:
        fail("the canonical brand CSS must define Geist as --av-font-sans", failures)
    for path, text in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", text, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    # Brand meaning and public identity.
    if "The Avenue for Business" not in index_html:
        fail("index.html must expose the canonical brand line: The Avenue for Business", failures)
    if "The Business Operating System" not in index_html:
        # Keep the descriptive product category available for search/clarity,
        # but do not allow it to replace the brand meaning entirely.
        fail("index.html should retain Business Operating System as the descriptive category", failures)

    # Neutral-first canonical visual layer.
    required_css_fragments = [
        "--av-primary: #111111",
        "--av-surface: #FFFFFF",
        "--av-surface-2: #F5F5F5",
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

    # Canonical layer must be imported after legacy CSS so its identity wins.
    if main_ts.find("./styles/avenize-brand-final.css") < main_ts.find("./index.css"):
        fail("avenize-brand-final.css must load after index.css", failures)

    # Cloudflare is the production route; Vercel is not a Git deployment target.
    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        fail("vercel.json must set git.deploymentEnabled=false", failures)
    if vercel.get("github", {}).get("autoAlias") is not False:
        fail("vercel.json must set github.autoAlias=false", failures)
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        fail("package.json deploy script must target Cloudflare", failures)
    # The deployed Worker is named `fabric` (the Cloudflare service name); keep it
    # aligned with wrangler.jsonc and the promotion/verification scripts.
    if '"name": "fabric"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must keep the canonical Worker entrypoint", failures)
    # Production promotion is delegated to Cloudflare Workers Builds, so the
    # manual PROMOTE workflow is optional. When present it must stay manual and
    # restricted to main.
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain restricted to main + PROMOTE", failures)

    print("=== Avenize Brand Constitution gate ===")
    print("brand: The Avenue for Business")
    print("typeface: Geist (self-hosted)")
    print("visual identity: neutral-first, human, non-AI")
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
