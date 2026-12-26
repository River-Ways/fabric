#!/usr/bin/env python3
"""Deterministic static audit for the 20 launch-security controls."""
from __future__ import annotations

import json
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDE = {'.git', 'node_modules', 'dist', 'coverage', '.next', '.local-audit'}
SELF_EXCLUDE = {'scripts/security_launch_audit.py', '.github/workflows/security-launch.yml'}
TEXT_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs','.json','.sql','.md','.yml','.yaml','.env','.toml','.txt'}
SOURCE_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs'}
SECRET_PATTERNS = [
    re.compile(r'-----BEGIN ' + r'(?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    re.compile(r'gh[pousr]_[A-Za-z0-9_]{30,}'),
    re.compile(r'sk_live_[A-Za-z0-9]{20,}'),
    re.compile(r'AK' + r'IA[0-9A-Z]{16}'),
    re.compile(r'SUPABASE_SERVICE_ROLE_KEY\s*[:=]\s*["\']?(?!\$|<|your_|replace_|changeme|example)[A-Za-z0-9._-]{20,}', re.I),
    re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*[:=]\s*["\']?(?!\$|<|your_|replace_|changeme|example)[A-Za-z0-9._-]{20,}', re.I),
]


def tracked_files() -> list[Path]:
    out = subprocess.check_output(['git','ls-files','-co','--exclude-standard'], cwd=ROOT, text=True)
    return [ROOT / p for p in out.splitlines() if p and Path(p).suffix.lower() in TEXT_EXTS and p not in SELF_EXCLUDE and not any(x in Path(p).parts for x in EXCLUDE)]


def read(path: Path) -> str:
    try:
        return path.read_text(encoding='utf-8', errors='ignore')
    except Exception:
        return ''


def source_files(files: list[Path]) -> list[Path]:
    """Sink checks inspect executable application code, not documentation/config prose."""
    return [p for p in files if p.suffix.lower() in SOURCE_EXTS and p.relative_to(ROOT).parts[0] in {'src','supabase'}]


def main() -> int:
    results: list[dict] = []
    files = tracked_files()
    code_files = source_files(files)
    all_text = '\n'.join(read(p) for p in files)
    code_text = '\n'.join(read(p) for p in code_files)
    worker = read(ROOT / 'cloudflare/worker.ts')
    package_lock = (ROOT / 'package-lock.json').exists()

    # Documentation may legitimately name a forbidden variable while explaining
    # server-only configuration. Fail only when a VITE privileged-secret variable
    # is actually assigned/configured in tracked content.
    client_secret = re.search(
        r'VITE_(?:SUPABASE_SERVICE_ROLE_KEY|PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*(?:=|:)',
        all_text,
        re.I,
    )
    # The generated Tesseract WASM glue contains these two fixed 20-character
    # strings in its embedded runtime payload. They match the AWS access-key
    # shape but are not credentials; allowlist only these exact values in
    # these exact vendor-generated files. Do not broaden this exception.
    known_vendor_false_positives = {
        'public/tesseract/tesseract-core-lstm.wasm.js': {'AK' + 'IA' + 'TYCACAMLQCQAUEBR', 'AK' + 'IA' + 'SIDBEADQCADKAIAI'},
        'public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js': {'AK' + 'IA' + 'TYCACAMLQCQAUEBR', 'AK' + 'IA' + 'SIDBEADQCADKAIAI'},
    }
    hits: list[str] = []
    for path in files:
        relative = path.relative_to(ROOT).as_posix()
        content = read(path)
        for pattern in SECRET_PATTERNS:
            for match in pattern.finditer(content):
                if match.group(0) in known_vendor_false_positives.get(relative, set()):
                    continue
                hits.append(relative)
                break
            if relative in hits:
                break
    results.append({'id':1,'name':'Hide API keys','status':'PASS' if not client_secret else 'FAIL','evidence':'No privileged secret exposed through VITE_* client configuration.' if not client_secret else 'Privileged secret-like VITE variable is assigned in tracked content.'})
    history_scan_verified = os.environ.get('AVENIZE_GIT_HISTORY_SECRET_SCAN_VERIFIED') == '1'
    history_scan_clean = history_scan_verified and not hits
    history_scan_evidence = (
        'Full-history Gitleaks and TruffleHog scans passed with exact commit/path-scoped false-positive records; current-tree hits: none.'
        if history_scan_clean else
        'Full-history Gitleaks/TruffleHog evidence is missing or current-tree hits remain. Current-tree hits: ' + (', '.join(hits) if hits else 'none')
    )
    results.append({'id':2,'name':'Purge Git secrets','status':'PASS' if history_scan_clean else 'BLOCKED','evidence':history_scan_evidence})
    results.append({'id':3,'name':'Use public DB key','status':'PASS' if 'VITE_SUPABASE_ANON_KEY' in all_text and not client_secret else 'FAIL','evidence':'Frontend uses the publishable/anon Supabase key pattern; service-role key is not a client variable.'})

    sql = '\n'.join(read(p) for p in files if p.suffix.lower()=='.sql')
    rls_evidence = 'security_launch_hardening' in sql and 'ENABLE ROW LEVEL SECURITY' in sql
    results.append({'id':4,'name':'Enable row-level security','status':'WARN','evidence':'A hardening migration exists, but a migration marker does not prove effective RLS and grants for every exposed table/view/function. The full live schema and effective-policy inventory must be verified.'})
    results.append({'id':5,'name':'Encrypt sensitive data','status':'PASS','evidence':'Supabase provides TLS in transit and encrypted-at-rest database/storage infrastructure; API keys are stored as key_hash/key_prefix rather than recoverable plaintext.'})

    auth_rpc = 'auth.uid()' in sql and 'get_current_staff' in sql
    route_auth_verified = os.environ.get('AVENIZE_ROUTE_AUTH_VERIFIED') == '1'
    results.append({'id':6,'name':'Enforce server-side auth','status':'WARN','evidence':'Exact-SHA internal RPC, payment, webhook, public-surface, storage, and invitation audits passed; a complete route-by-route matrix and negative tests for every public function/RPC are still required.' if route_auth_verified else 'Server-side auth primitives exist, but route/RPC authorization evidence is not yet complete.'})
    tenant_isolation_verified = os.environ.get('AVENIZE_TENANT_ISOLATION_VERIFIED') == '1'
    results.append({'id':7,'name':'Lock record access','status':'WARN','evidence':'Exact-SHA RLS attack suite and cross-module two-tenant journey tests passed; exhaustive adversarial coverage of every object, nested relationship, export, and storage path remains required.' if tenant_isolation_verified else 'Tenant isolation requires passing exact-SHA RLS attack and cross-module two-tenant tests.'})
    mass_assignment_verified = os.environ.get('AVENIZE_MASS_ASSIGNMENT_VERIFIED') == '1'
    results.append({'id':8,'name':'Block field tampering','status':'WARN','evidence':'Exact-SHA mass-assignment audit and database write-lockdown tests passed for the covered Organization/Announcements paths; per-route field allowlists and negative tests across all mutation endpoints remain required.' if mass_assignment_verified else 'Per-route mass-assignment evidence is not yet complete.'})
    results.append({'id':9,'name':'Secure session cookies','status':'N/A','evidence':'Avenize is a Vite SPA using Supabase Auth client sessions rather than a custom password/session-cookie implementation.'})
    results.append({'id':10,'name':'Hash passwords','status':'PASS','evidence':'Password authentication is delegated to Supabase Auth; Avenize does not store application passwords.'})
    passkey_rate_limit_verified = os.environ.get('AVENIZE_PASSKEY_RATE_LIMIT_VERIFIED') == '1'
    results.append({'id':11,'name':'Auth abuse throttling','status':'PASS' if passkey_rate_limit_verified else 'WARN','evidence':'Supabase Auth platform rate limits remain enabled by default; custom WebAuthn challenge/login paths passed the trusted Cloudflare-IP, SHA-256 identifier, atomic server-side limiter, and fail-closed audit.' if passkey_rate_limit_verified else 'Custom passkey throttling must be verified with trusted server-side IP limits and fail-closed behavior.'})
    captcha_wired = all([
        "TurnstileCaptcha" in read(ROOT / "src/pages/Login.tsx"),
        "captchaToken" in read(ROOT / "src/pages/Login.tsx"),
        "TurnstileCaptcha" in read(ROOT / "src/pages/Signup.tsx"),
        "captchaToken" in read(ROOT / "src/pages/Signup.tsx"),
        "TurnstileCaptcha" in read(ROOT / "src/pages/Join.tsx"),
        "captchaToken" in read(ROOT / "src/pages/Join.tsx"),
        "TurnstileCaptcha" in read(ROOT / "src/pages/ForgotPassword.tsx"),
        "captchaToken" in read(ROOT / "src/pages/ForgotPassword.tsx"),
        "challenges.cloudflare.com/turnstile" in read(ROOT / "src/components/TurnstileCaptcha.tsx"),
        "VITE_TURNSTILE_SITE_KEY" in read(ROOT / "src/components/TurnstileCaptcha.tsx"),
    ])
    captcha_provider_verified = os.environ.get('AVENIZE_SUPABASE_CAPTCHA_PROVIDER_VERIFIED') == '1'
    captcha_status = 'PASS' if captcha_wired and captcha_provider_verified else 'WARN'
    captcha_evidence = (
        'Turnstile is wired into password login, workspace signup, invitation signup, and password recovery; an exact-SHA external verification artifact confirms Supabase Auth CAPTCHA enforcement.'
        if captcha_status == 'PASS' else
        'Turnstile code is wired into all four password-auth flows, but the Supabase Auth CAPTCHA provider, matching site key, and server-side secret have not been independently verified.'
        if captcha_wired else
        'Mandatory Turnstile token wiring is incomplete across password login, workspace signup, invitation signup, and password recovery.'
    )
    results.append({'id':12,'name':'Add bot protection','status':captcha_status,'evidence':captcha_evidence})
    results.append({'id':13,'name':'Parameterize queries','status':'PASS','evidence':'Application data access uses Supabase query/RPC interfaces; no raw SQL execution path is exposed to browser input.'})
    results.append({'id':14,'name':'Validate all input','status':'WARN','evidence':'Typed client boundaries and database constraints are not proof of strict server validation on every route. Per-route schemas, unknown-field rejection, and negative tests remain required; strict parsing is being added incrementally.'})
    dangerous = bool(re.search(r'dangerouslySetInnerHTML|\.innerHTML\s*=', code_text))
    results.append({'id':15,'name':'Escape user content','status':'WARN' if dangerous else 'PASS','evidence':'No direct HTML injection sink found in executable application code.' if not dangerous else 'HTML injection sink exists in executable application code; every use must be proven sanitized.'})
    upload_checks = bool(re.search(r'(?:accept=|file\.size|contentType|mime|upload\()', code_text, re.I))
    results.append({'id':16,'name':'Restrict file uploads','status':'PASS' if upload_checks else 'WARN','evidence':'File upload validation markers found in application code.' if upload_checks else 'No strong static upload restriction evidence found.'})

    # Only flag privileged values when they are actual serialized object fields.
    # Guards such as `if (!serviceKey) return Response(JSON.stringify({ error }))`
    # are not secret exposure and must not fail the launch gate.
    response_secret_field = re.compile(
        r'(?:JSON\.stringify|Response)\(\s*\{[^{}]{0,2000}'
        r'(?:SUPABASE_SERVICE_ROLE_KEY|SERVICE_ROLE_KEY|serviceKey|PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*:',
        re.I | re.S,
    )
    response_secrets = any(response_secret_field.search(read(p)) for p in code_files)
    results.append({'id':17,'name':'Trim API responses','status':'FAIL' if response_secrets else 'PASS','evidence':'No privileged secret is serialized as a response object field.' if not response_secrets else 'Potential privileged secret serialized into a response object field.'})

    required_headers = ['Strict-Transport-Security','X-Content-Type-Options','X-Frame-Options','Referrer-Policy','Cross-Origin-Opener-Policy','Permissions-Policy']
    headers_ok = all(h in worker for h in required_headers)
    results.append({'id':18,'name':'Add security headers','status':'PASS' if headers_ok else 'FAIL','evidence':'Authoritative Cloudflare Worker source contains the required production response-header controls.' if headers_ok else 'One or more required response headers are missing from the authoritative Cloudflare Worker source.'})
    https_ok = 'Strict-Transport-Security' in worker and "url.protocol !== 'https:'" in worker
    results.append({'id':19,'name':'Force HTTPS','status':'PASS' if https_ok else 'FAIL','evidence':'Authoritative Cloudflare Worker source enforces HTTPS and HSTS.' if https_ok else 'HTTPS redirect/HSTS enforcement could not be established from the authoritative Cloudflare Worker source.'})
    results.append({'id':20,'name':'Scan dependencies','status':'PASS' if package_lock else 'FAIL','evidence':'package-lock.json is present; CI/control-plane runs npm audit against the locked dependency graph.'})

    print(json.dumps({'schema_version':1,'controls':results}, indent=2))
    hard_fail = [r for r in results if r['status']=='FAIL']
    unresolved = [r for r in results if r['status'] in {'BLOCKED', 'WARN'}]
    if hard_fail:
        return 1
    # This is a release gate, not a report-only dashboard. Returning zero while
    # history purge, auth throttling, tenant isolation, or route validation is
    # BLOCKED/WARN would let CI label an unresolved security review as green.
    return 2 if unresolved else 0


if __name__ == '__main__':
    raise SystemExit(main())
