#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v4 Avenize identity:
- public tagline: “Your business, in clear view.”
- Newsreader / Plus Jakarta Sans / JetBrains Mono typography
- forest / parchment / obsidian / slate / emerald / solar-gold palette
- no purple/violet AI identity treatment in the canonical layer
- Vercel branch Preview deployments enabled; main production deployment disabled
- Cloudflare Worker retains security headers and production promotion remains explicit/manual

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
    constitution_css = read_if_exists("src/styles/avenize-constitution.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")
    marketing_html = read("public/marketing/index.html")
    brand_doc = read("AVENIZE-BRAND-CONSTITUTION.md")
    typography_doc = read("docs/constitution/AVENIZE_TYPOGRAPHY.md")
    static_css = read("public/discovery.css")
    static_tokens = read("public/avenize-static-tokens.css")
    font_copy = read("scripts/copy-public-brand-fonts.mjs")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    deps = package.get("dependencies", {})
    font_packages = {
        "@fontsource-variable/newsreader": "5.3.1",
        "@fontsource-variable/plus-jakarta-sans": "5.3.1",
        "@fontsource-variable/jetbrains-mono": "5.3.1",
    }
    for package_name, version in font_packages.items():
        if deps.get(package_name) != version:
            fail(f"package.json must pin {package_name} to {version}", failures)
    for font_path in (
        "@fontsource-variable/newsreader/wght.css",
        "@fontsource-variable/plus-jakarta-sans/wght.css",
        "@fontsource-variable/jetbrains-mono/wght.css",
    ):
        if font_path not in main_ts:
            fail(f"src/main.tsx must load the self-hosted font asset {font_path}", failures)
    if not constitution_css:
        fail("the canonical v4 token layer src/styles/avenize-constitution.css is missing", failures)
    if "Hanken Grotesk Variable" in main_ts or "Hanken Grotesk Variable" in brand_css:
        fail("retired Hanken Grotesk must not remain the canonical Avenize typeface", failures)
    for path, text in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", text, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    if "Newsreader" not in typography_doc or "Plus Jakarta Sans" not in typography_doc or "JetBrains Mono" not in typography_doc:
        fail("AVENIZE_TYPOGRAPHY.md must define the three approved v4 typeface roles", failures)
    if "Do not reintroduce Hanken Grotesk" not in typography_doc:
        fail("AVENIZE_TYPOGRAPHY.md must explicitly prohibit the retired Hanken primary typeface", failures)
    if '@import url("/avenize-static-tokens.css")' not in static_css or '@import url("/avenize-fonts.css")' not in static_css:
        fail("public/discovery.css must load canonical static tokens and generated self-hosted fonts", failures)
    for token in ("#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B"):
        if token not in static_tokens:
            fail(f"public/avenize-static-tokens.css is missing approved palette token {token}", failures)
    if "copy-public-brand-fonts.mjs" not in package.get("scripts", {}).get("build", "") or "path.join(root, 'dist', 'fonts')" not in font_copy:
        fail("the build must copy self-hosted font assets into the static public output", failures)

    if "Your business, in clear view." not in brand_doc:
        fail("AVENIZE-BRAND-CONSTITUTION.md must publish the approved tagline", failures)
    for token in ("#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B"):
        if token not in brand_doc:
            fail(f"AVENIZE-BRAND-CONSTITUTION.md is missing approved palette token {token}", failures)

    if "Your business, in clear view." not in marketing_html:
        fail("public/marketing/index.html must expose the approved public tagline", failures)
    if "The Avenue for Business" in marketing_html or "The Avenue for Business" in index_html:
        fail("shipped public/app HTML must not restore the retired public brand line", failures)
    for metadata in (
        '<title>avenize — Your business, in clear view.</title>',
        'name="theme-color" content="#12372A"',
        'property="og:title"',
        'name="twitter:title"',
    ):
        if metadata not in marketing_html:
            fail(f"public/marketing/index.html is missing approved public brand metadata: {metadata}", failures)
    for metadata in (
        '<title>Avenize App | Business Operating System</title>',
        'name="title" content="Avenize App | Business Operating System"',
        'name="robots" content="noindex, nofollow"',
        'name="googlebot" content="noindex, nofollow"',
        'rel="canonical" href="https://app.avenize.com/"',
        'name="theme-color" content="#12372A"',
    ):
        if metadata not in index_html:
            fail(f"index.html app shell is missing required noindex/app metadata: {metadata}", failures)
    if "application/ld+json" in index_html:
        fail("index.html app shell must not carry marketing structured data", failures)

    required_css_fragments = [
        "--av-color-forest: #12372A",
        "--av-color-parchment: #F5F1E6",
        "--av-color-obsidian: #101614",
        "--av-color-midnight-slate: #55615C",
        "--av-color-electric-emerald: #0F7A55",
        "--av-color-solar-gold: #D9A21B",
    ]
    for fragment in required_css_fragments:
        if fragment not in constitution_css:
            fail(f"canonical v4 brand token layer missing approved palette rule: {fragment}", failures)
    for fragment in ("--av-primary: var(--av-color-forest)", "--av-surface: var(--av-color-parchment)", "--av-text: var(--av-color-obsidian)"):
        if fragment not in app_css:
            fail(f"authenticated app brand overrides must map to v4 semantic tokens: {fragment}", failures)
    for retired in ("#8B5CF6", "#6366F1", "from-purple-", "via-purple-", "to-purple-"):
        if retired.lower() in brand_css.lower() or retired.lower() in app_css.lower():
            fail(f"retired AI/gradient identity token remains in canonical app brand CSS: {retired}", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if 'import "../index.css"' not in css_entry or 'import "./avenize-constitution.css"' not in css_entry or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-constitution.css"'):
        fail("the canonical stylesheet entrypoint must load index.css before the v4 token layer", failures)

    deployment_policy = vercel.get("git", {}).get("deploymentEnabled")
    if not isinstance(deployment_policy, dict) or deployment_policy.get("main") is not False:
        fail("vercel.json must allow branch Previews while keeping the main production branch disabled", failures)
    if vercel.get("ignoreCommand") != "node scripts/vercel-ignore-command.mjs":
        fail("vercel.json must use the controlled Preview-only ignore command", failures)
    if vercel.get("github", {}).get("autoAlias") is not False:
        fail("vercel.json must set github.autoAlias=false", failures)
    if vercel.get("headers") is not None:
        fail("vercel.json must not declare security headers; the Cloudflare Worker owns them", failures)
    rewrites = vercel.get("rewrites", [])
    redirects = vercel.get("redirects", [])
    def has_host_rule(rules, source, host, destination):
        return any(rule.get("source") == source and rule.get("destination") == destination and any(item.get("type") == "host" and item.get("value") == host for item in rule.get("has", [])) for rule in rules)
    if not has_host_rule(rewrites, "/", "avenize.com", "/marketing/index.html"):
        fail("Vercel must route avenize.com root to the static marketing homepage", failures)
    if not has_host_rule(rewrites, "/(.*)", "app.avenize.com", "/index.html"):
        fail("Vercel must route app.avenize.com to the app shell", failures)
    if not any(rule.get("source") == "/security" and rule.get("destination") == "/answers/avenize-security" for rule in redirects):
        fail("Vercel must preserve the public Security overview route", failures)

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
    print("brand: Your business, in clear view.")
    print("typefaces: Newsreader / Plus Jakarta Sans / JetBrains Mono (self-hosted)")
    print("visual identity: forest / parchment / obsidian / slate / emerald / solar gold")
    print("deployment policy: Vercel branch Previews only; main production disabled; Cloudflare promotion remains explicit/manual")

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
