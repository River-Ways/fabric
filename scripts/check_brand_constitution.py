#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v3 Avenize identity:
- Avenize business operating system identity
- Hanken Grotesk Variable typography
- neutral-first brand treatment
- no purple/violet AI identity treatment in the canonical layer
- Vercel as the primary web deployment path
- Cloudflare retained as a controlled fallback

It deliberately checks effective brand files instead of historical design notes
or agent skills, which may contain retired references for provenance.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")


def read_if_exists(path: str) -> str:
    """Read an optional file.

    Vercel is the primary web host. Cloudflare remains a controlled fallback, so
    its manual PROMOTE workflow may legitimately be absent. When present, it is
    still validated, but its absence must not crash the gate.
    """
    try:
        return read(path)
    except OSError:
        return ""


def csp_allows_origin(policy: str, directive: str, expected_origin: str) -> bool:
    expected = urlsplit(expected_origin)
    for entry in policy.split(";"):
        parts = entry.strip().split()
        if not parts or parts[0] != directive:
            continue
        for source in parts[1:]:
            parsed = urlsplit(source)
            if (
                parsed.scheme == expected.scheme == "https"
                and parsed.netloc == expected.netloc
                and parsed.path in ("", "/")
                and not parsed.query
                and not parsed.fragment
                and not parsed.username
                and not parsed.password
            ):
                return True
    return False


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

    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)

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

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if 'import "../index.css"' not in css_entry or 'import "./avenize-brand-final.css"' not in css_entry or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-brand-final.css"'):
        fail("the canonical stylesheet entrypoint must load index.css before runtime overrides", failures)

    if vercel.get("git", {}).get("deploymentEnabled", {}).get("main") is not True:
        fail("vercel.json must enable the main production branch", failures)
    if vercel.get("framework") != "vite" or vercel.get("outputDirectory") != "dist":
        fail("vercel.json must configure the Vite dist build output", failures)
    if vercel.get("buildCommand") != "npm run build" or vercel.get("installCommand") != "npm ci":
        fail("vercel.json must use reproducible npm build/install commands", failures)
    vercel_headers = [header for entry in vercel.get("headers", []) for header in entry.get("headers", [])]
    csp = next((header.get("value", "") for header in vercel_headers if header.get("key", "").lower() == "content-security-policy"), "")
    if not csp_allows_origin(csp, "script-src", "https://connect.facebook.net"):
        fail("Vercel CSP must permit the exact consent-gated Meta Pixel origin", failures)
    if not csp_allows_origin(csp, "script-src", "https://www.googletagmanager.com"):
        fail("Vercel CSP must permit the exact consent-gated Google tag origin", failures)
    if package.get("scripts", {}).get("deploy") != "vercel deploy --prod":
        fail("package.json deploy script must target Vercel", failures)
    cloudflare_deploy = package.get("scripts", {}).get("deploy:cloudflare", "")
    if "wrangler" not in cloudflare_deploy:
        fail("Cloudflare fallback deploy script must remain explicitly named", failures)
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must keep the canonical Avenize Worker entrypoint", failures)
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain restricted to main + PROMOTE", failures)

    print("=== Avenize Brand Constitution gate ===")
    print("brand: Avenize")
    print("typeface: Hanken Grotesk Variable (self-hosted)")
    print("visual identity: neutral-first, human, non-AI")
    print("production route: Vercel primary; Cloudflare controlled fallback")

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
