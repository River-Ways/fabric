#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the approved Avenize identity:
- The Home of Human Progress
- Forest / parchment / obsidian / slate / emerald / solar-gold palette
- Fraunces / Plus Jakarta Sans / JetBrains Mono typography
- lowercase text-only avenize wordmark; no standalone icon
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
            if re.search(r"Hanken Grotesk|Google Sans|Geist(?: Sans| Mono)?", text, re.IGNORECASE):
                failures.append(f"retired typeface reference found in {path.relative_to(ROOT)}")
            if re.search(r'<AvenizeMark[^>]*\\/>\\s*<span[^>]*>\\s*Avenize\\s*</span>', text):
                failures.append(f"duplicate Avenize wordmark lockup found in {path.relative_to(ROOT)}")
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
    wordmark_component = read("src/components/AvenizeMark.tsx")
    logo_svg = read("public/logo.svg")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    deps = package.get("dependencies", {})
    required_fonts = {
        "@fontsource-variable/fraunces": "5.3.2",
        "@fontsource-variable/plus-jakarta-sans": "5.3.1",
        "@fontsource-variable/jetbrains-mono": "5.3.1",
    }
    for font_package, version in required_fonts.items():
        if deps.get(font_package) != version:
            fail(f"package.json must pin {font_package} to {version}", failures)
    required_font_imports = (
        "@fontsource-variable/fraunces/wght.css",
        "@fontsource-variable/plus-jakarta-sans/wght.css",
        "@fontsource-variable/jetbrains-mono/wght.css",
    )
    for font_import in required_font_imports:
        if font_import not in main_ts:
            fail(f"src/main.tsx must load the self-hosted font: {font_import}", failures)
    for token in (
        "Plus Jakarta Sans Variable",
        "Fraunces Variable",
        "JetBrains Mono Variable",
    ):
        if token not in brand_css:
            fail(f"the canonical brand CSS must define the approved typeface token: {token}", failures)
    for path, text in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", text, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    if "<svg" in wordmark_component.lower() or "<path" in wordmark_component.lower() or "avenize" not in wordmark_component:
        fail("AvenizeMark compatibility component must render only the lowercase text wordmark", failures)
    if "<text" not in logo_svg or ">avenize</text>" not in logo_svg or "<path" in logo_svg:
        fail("public/logo.svg must be a text-only lowercase avenize wordmark", failures)
    if "The Home of Human Progress" not in index_html:
        fail("index.html must expose the canonical brand line: The Home of Human Progress", failures)
    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)
    if "the avenue for business" in index_html.lower():
        fail("index.html must not use the rejected Avenue for Business positioning", failures)

    required_css_fragments = [
        "--av-primary: #12372A",
        "--av-surface: #F5F1E6",
        "--av-text: #101614",
        "--av-text-secondary: #55615C",
        "--av-success: #0F7A55",
        "--av-accent: #D9A21B",
        "--av-font-sans:",
        "--av-font-display:",
        "--av-font-mono:",
        "--av-gradient: none",
        "--av-atmosphere: none",
        "--av-glass-blur: 0px",
        "backdrop-filter: none",
    ]
    for fragment in required_css_fragments:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing required Avenize v4 rule: {fragment}", failures)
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
    print("brand: The Home of Human Progress")
    print("typeface: Fraunces + Plus Jakarta Sans + JetBrains Mono (self-hosted)")
    print("visual identity: forest-led, human, connected progress")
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
