#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v3 Avenize identity:
- The Avenue for Business
- Hanken Grotesk Variable typography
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
            if re.search(r"Google Sans|Geist(?: Sans| Mono)?", text, re.IGNORECASE):
                failures.append(f"retired Google Sans/Geist runtime reference found in {path.relative_to(ROOT)}")
    return sorted(set(failures))


def check_public_identity() -> list[str]:
    """Scan public assets for approved self-hosted typography and page wiring."""
    failures: list[str] = []
    public_dir = ROOT / "public"
    fonts_dir = public_dir / "fonts"
    required_fonts = (
        "hanken-grotesk-latin-wght-normal.woff2",
        "hanken-grotesk-latin-ext-wght-normal.woff2",
        "hanken-grotesk-vietnamese-wght-normal.woff2",
        "hanken-grotesk-cyrillic-ext-wght-normal.woff2",
    )
    for name in required_fonts:
        path = fonts_dir / name
        if not path.is_file():
            failures.append(f"public/fonts/{name} must ship the approved self-hosted Hanken Grotesk Variable font")
            continue
        if not path.read_bytes().startswith(b"wOF2"):
            failures.append(f"public/fonts/{name} must be a valid WOFF2 font file")

    for path in sorted(fonts_dir.rglob("*")):
        if not path.is_file() or path.suffix.lower() not in {".woff", ".woff2", ".ttf", ".otf"}:
            continue
        if path.suffix.lower() == ".woff2" and path.name.startswith("hanken-grotesk-"):
            continue
        failures.append(f"unapproved public font file found: {path.relative_to(ROOT).as_posix()}")

    for rel in ("public/discovery.css", "public/avenize-bootstrap.css"):
        css = read_if_exists(rel)
        if "Hanken Grotesk Variable" not in css:
            failures.append(f"{rel} must use the self-hosted Hanken Grotesk Variable font")
        if "@font-face" not in css:
            failures.append(f"{rel} must declare self-hosted Hanken Grotesk @font-face rules")
        for name in required_fonts:
            if f"/fonts/{name}" not in css:
                failures.append(f"{rel} must reference the self-hosted font file /fonts/{name}")

    external_font_hosts = (
        "fonts.googleapis.com",
        "fonts.gstatic.com",
        "fonts.bunny.net",
        "use.typekit.net",
        "fonts.cdnfonts.com",
    )
    font_family_declaration = re.compile(r"(?i)font-family\s*:\s*([^;{}<>]+)")
    font_shorthand_declaration = re.compile(r"(?i)font\s*:\s*([^;{}<>]+)")
    retired_font_name = re.compile(r"(?i)\b(?:Inter|Geist(?:\s+(?:Sans|Mono))?|Google Sans)\b")
    self_hosted_font_url = re.compile(r"url\(\s*[\"']?/fonts/([^\"')]+)[\"']?\s*\)", re.IGNORECASE)

    html_files = sorted(public_dir.rglob("*.html"))
    asset_files = html_files + sorted(public_dir.rglob("*.css"))
    for path in asset_files:
        rel = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8", errors="ignore")
        lowered = text.lower()
        for host in external_font_hosts:
            if host in lowered:
                failures.append(f"external font service reference found in {rel}: {host}")
        for match in font_family_declaration.finditer(text):
            if "Hanken Grotesk Variable" not in match.group(1):
                failures.append(f"unapproved font-family declaration found in {rel}")
        for match in font_shorthand_declaration.finditer(text):
            if retired_font_name.search(match.group(1)):
                failures.append(f"retired font reference found in {rel}")
        if re.search(r"(?i)\bGeist(?:\s+(?:Sans|Mono))?\b|Google Sans", text):
            failures.append(f"retired Geist/Google Sans reference found in {rel}")
        if re.search(r"(?i)(?:inter-latin|google-sans-flex|geist)[\w.-]*\.(?:woff2?|ttf|otf)", text):
            failures.append(f"retired font file reference found in {rel}")
        for font_url in self_hosted_font_url.findall(text):
            if not (public_dir / "fonts" / font_url).is_file():
                failures.append(f"missing self-hosted font file referenced by {rel}: {font_url}")

    for path in html_files:
        rel = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8", errors="ignore")
        uses_shared_css = "/discovery.css" in text or "/avenize-bootstrap.css" in text
        uses_inline_font = "@font-face" in text and "Hanken Grotesk Variable" in text
        if not (uses_shared_css or uses_inline_font):
            failures.append(f"public page must load the approved self-hosted Hanken Grotesk font: {rel}")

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

    if "The Avenue for Business" not in index_html:
        fail("index.html must expose the canonical brand line: The Avenue for Business", failures)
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
    print("brand: The Avenue for Business")
    print("typeface: Hanken Grotesk Variable (self-hosted)")
    print("visual identity: neutral-first, human, non-AI")
    print("production route: Cloudflare; Vercel Git deployments disabled")

    failures.extend(check_runtime_identity())
    failures.extend(check_public_identity())

    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1

    print("PASS: Avenize Brand Constitution is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
