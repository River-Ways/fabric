#!/usr/bin/env python3
"""Avenize Brand Constitution — current brand identity and release-route gate.

Protects the approved forest / parchment / obsidian identity, semantic accents,
and the controlled Cloudflare release path. Historical brand notes are not
treated as current runtime requirements.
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
        package = json.loads(read("package.json"))
        vercel = json.loads(read("vercel.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read required configuration: {exc}")
        return 1

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")
    marketing_html = read("public/marketing/index.html")
    landing_html = read("src/pages/LandingCanonical.tsx")
    login_html = read("src/pages/Login.tsx")
    signup_html = read("src/pages/Signup.tsx")
    forgot_html = read("src/pages/ForgotPassword.tsx")
    update_password_html = read("src/pages/UpdatePassword.tsx")
    signup_entry_html = read("src/components/SignupEntryChoice.tsx")
    cookie_consent_html = read("src/components/CookieConsent.tsx")
    branding_context = read("src/lib/BrandingContext.tsx")
    brand_constitution = read("AVENIZE-BRAND-CONSTITUTION.md")
    typography_constitution = read("docs/constitution/AVENIZE_TYPOGRAPHY.md")
    public_css = read("public/discovery.css")
    mark_component = read("src/components/AvenizeMark.tsx")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    required_brand_tokens = {
        "primary forest": "--av-primary: #12372A",
        "obsidian text": "--av-text: #101614",
        "parchment surface": "--av-surface: #F5F1E6",
        "emerald success": "--av-success: #0F7A55",
        "solar gold accent": "--av-accent: #D9A21B",
    }
    for label, token in required_brand_tokens.items():
        if token not in brand_css:
            failures.append(f"canonical brand CSS is missing {label} token: {token}")
    if "--av-primary: #12372A" not in app_css or "--av-text: #101614" not in app_css:
        failures.append("authenticated app overrides must use forest primary and obsidian text")
    for token in ("--av-public-ink: #101614", "--av-public-paper: #F5F1E6", "--av-public-accent: #12372A"):
        if token not in public_css:
            failures.append(f"public marketing CSS is missing current brand token: {token}")
    if 'content="#12372A"' not in index_html and 'content="#12372a"' not in index_html.lower():
        failures.append("index.html theme-color must use the approved forest token")
    if "The Avenue for Business" in index_html or "The Avenue for Business" in brand_css or "The Avenue for Business" in marketing_html:
        failures.append("retired 'The Avenue for Business' positioning must not be presented as current brand identity")
    if "The Avenue for Business" in brand_constitution or "Hanken Grotesk" in brand_constitution or "Hanken Grotesk" in typography_constitution:
        failures.append("canonical brand and typography documents must not retain retired identity rules")
    for required_type in ("Fraunces", "Inter", "JetBrains Mono"):
        if required_type not in typography_constitution:
            failures.append(f"typography constitution is missing approved type role: {required_type}")
    if marketing_html.count("<span>avenize<small>") != 2 or ">AVENIZE<" in marketing_html or 'class="brand-symbol"' in marketing_html:
        failures.append("public marketing header and footer must use the lowercase text-only avenize wordmark")
    homepage_header = re.search(r'<header className="av-home-nav".*?</header>', landing_html, re.DOTALL)
    if not homepage_header or '<span className="av-home-nav__brand-name">avenize</span>' not in homepage_header.group(0) or "<AvenizeMark" in homepage_header.group(0) or ">AVENIZE<" in homepage_header.group(0):
        failures.append("live React homepage header must use the lowercase text-only avenize wordmark")
    signup_entry_header = re.search(r'<header className="mb-10.*?</header>', signup_entry_html, re.DOTALL)
    auth_lockups = (login_html, signup_html, forgot_html, update_password_html)
    if any("<AvenizeMark" in source or ">Avenize<" in source for source in auth_lockups):
        failures.append("login, signup and recovery lockups must use the lowercase text-only avenize wordmark")
    if not signup_entry_header or "<AvenizeMark" in signup_entry_header.group(0) or ">avenize<" not in signup_entry_header.group(0):
        failures.append("signup entry header must use the lowercase text-only avenize wordmark")
    if "images.pexels.com" in signup_html or "bg-black/45" in signup_html:
        failures.append("signup hero must use the approved forest surface, not blue-tinted external photography")
    if any(token in cookie_consent_html for token in ("#155BB4", "#1247A0", "text-[#155BB4]", "bg-[#155BB4]")):
        failures.append("cookie consent must use the approved forest/parchment palette, not retired blue actions")
    if "bg-[var(--av-primary)]" not in cookie_consent_html or "text-[var(--av-surface)]" not in cookie_consent_html:
        failures.append("cookie consent primary actions must use forest with parchment contrast text")
    if "root.dataset.avenizeSurface !== 'app'" not in branding_context:
        failures.append("customer branding must be scoped to the authenticated Avenize app surface")
    if any(token in branding_context for token in ("root.style.setProperty('--av-primary'", "root.style.setProperty('--av-surface'", "root.style.setProperty('--av-text'", "root.style.setProperty('--av-accent'")):
        failures.append("customer branding must not override Avenize core colour tokens")
    if "root.style.setProperty('--av-customer-accent'" not in branding_context or "rgb(6, 74, 143)" in branding_context:
        failures.append("customer branding must use the customer-accent channel and Avenize defaults")
    if "/brand/avenize-mark-dark.jpg" not in mark_component or "/brand/avenize-mark-light.jpg" not in mark_component:
        failures.append("AvenizeMark must support both approved uploaded artwork treatments")
    if "import './styles/avenize.css'" not in main_ts:
        failures.append("src/main.tsx must use the single canonical stylesheet entrypoint")
    for font_import in ("@fontsource-variable/fraunces/wght.css", "@fontsource-variable/inter/wght.css", "@fontsource-variable/jetbrains-mono/wght.css"):
        if font_import not in main_ts:
            failures.append(f"src/main.tsx is missing self-hosted font import: {font_import}")
    for font_token in ('--av-font-display: "Fraunces Variable"', '--av-font-sans: "Inter Variable"', '--av-font-mono: "JetBrains Mono Variable"'):
        if font_token not in brand_css:
            failures.append(f"canonical brand CSS is missing typography token: {font_token}")
    if ('import "../index.css"' not in css_entry and 'import "../index.css";' not in css_entry) or not css_entry.rstrip().endswith('@import "./avenize-brand-final.css";'):
        failures.append("canonical stylesheet entrypoint must load foundational CSS and apply the brand layer last")

    for path, source in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", source, re.IGNORECASE):
            failures.append(f"retired Google Sans runtime reference found in {path}")

    if vercel.get("git", {}).get("deploymentEnabled") is not True:
        failures.append("vercel.json must enable Git deployments for PR Preview validation")
    if vercel.get("github", {}).get("autoAlias") is not False:
        failures.append("vercel.json must keep github.autoAlias=false so Preview cannot claim production domains")
    if vercel.get("ignoreCommand") != "node scripts/vercel-ignore-command.mjs":
        failures.append("vercel.json must use the fail-closed Vercel PR Preview ignore command")
    if vercel.get("buildCommand") != "node scripts/vercel-build.mjs":
        failures.append("vercel.json must use the guarded Vercel Preview build command")
    vercel_build = read("scripts/vercel-build.mjs")
    if "spawnSync('dnf', ['install', '-y', 'nspr', 'nss']" not in vercel_build or "spawnSync('npm', ['run', 'build']" not in vercel_build:
        failures.append("Vercel Preview build must install Chromium runtime libraries and run the standard build")
    preview_policy = read("scripts/vercel-preview-policy.mjs")
    if "environment === 'preview'" not in preview_policy or "VERCEL_GIT_PULL_REQUEST_ID" not in preview_policy or "branch !== 'main'" not in preview_policy:
        failures.append("Vercel Preview policy must require preview environment, non-main branch and PR metadata")
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        failures.append("package.json deploy script must target Cloudflare")
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        failures.append("wrangler.jsonc must keep the canonical Avenize Worker entrypoint")
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            failures.append("Cloudflare production promotion must remain explicit/manual")
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            failures.append("Cloudflare production promotion must remain restricted to main + PROMOTE")

    failures.extend(check_runtime_identity())
    print("=== Avenize Brand Constitution gate ===")
    print("brand: lowercase avenize wordmark + approved mark")
    print("palette: forest / parchment / obsidian; emerald + solar gold semantics")
    print("production route: Cloudflare; Vercel PR previews only; auto-alias disabled")
    if failures:
        print("BRAND CONSTITUTION VIOLATIONS:")
        for failure in sorted(set(failures)):
            print(f"  ✗ {failure}")
        return 1
    print("PASS: current Avenize Brand Constitution is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
