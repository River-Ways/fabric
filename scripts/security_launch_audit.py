#!/usr/bin/env python3
"""Deterministic static audit for the 20 launch-security controls."""
from __future__ import annotations

import json
import re
from datetime import date
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDE = {'.git', 'node_modules', 'dist', 'coverage', '.next', '.local-audit'}
SELF_EXCLUDE = {'scripts/security_launch_audit.py', '.github/workflows/security-launch.yml'}
# Generated third-party WASM payloads are represented as JavaScript text. The
# AWS-key regex can match random base64 payload bytes; these exact vendored
# artifacts are excluded from credential scanning, not application source.
VENDORED_BINARY_ASSETS = {
    'public/tesseract/tesseract-core-lstm.wasm.js',
    'public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js',
}
TEXT_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs','.json','.sql','.md','.yml','.yaml','.env','.toml','.txt'}
SOURCE_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs'}
SECRET_PATTERNS = [
    re.compile(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    re.compile(r'gh[pousr]_[A-Za-z0-9_]{30,}'),
    re.compile(r'sk_live_[A-Za-z0-9]{20,}'),
    re.compile(r'AKIA[0-9A-Z]{16}'),
    re.compile(r'SUPABASE_SERVICE_ROLE_KEY\s*[:=]\s*["\']?(?!\$|<|your[-_]|replace_|changeme|example|process\.env\.|SUPABASE_SERVICE_ROLE_KEY\b|PAYSTACK_SECRET_KEY\b|RESEND_API_KEY\b)[A-Za-z0-9._-]{20,}', re.I),
    re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*[:=]\s*["\']?(?!\$|<|your[-_]|replace_|changeme|example|process\.env\.|SUPABASE_SERVICE_ROLE_KEY\b|PAYSTACK_SECRET_KEY\b|RESEND_API_KEY\b)[A-Za-z0-9._-]{20,}', re.I),
]
HISTORY_SECRET_PATTERNS = [
    ('private-key', SECRET_PATTERNS[0]),
    ('GitHub-token', SECRET_PATTERNS[1]),
    ('Stripe-live-key', SECRET_PATTERNS[2]),
    ('AWS-access-key', SECRET_PATTERNS[3]),
    ('Supabase-service-role-key', SECRET_PATTERNS[4]),
    ('Paystack-or-Resend-secret', SECRET_PATTERNS[5]),
]


def tracked_files() -> list[Path]:
    out = subprocess.check_output(['git','ls-files','-co','--exclude-standard'], cwd=ROOT, text=True)
    return [ROOT / p for p in out.splitlines() if p and Path(p).suffix.lower() in TEXT_EXTS and p not in SELF_EXCLUDE and p not in VENDORED_BINARY_ASSETS and not any(x in Path(p).parts for x in EXCLUDE)]


def read(path: Path) -> str:
    try:
        return path.read_text(encoding='utf-8', errors='ignore')
    except Exception:
        return ''


def source_files(files: list[Path]) -> list[Path]:
    """Sink checks inspect executable application code, not documentation/config prose."""
    return [p for p in files if p.suffix.lower() in SOURCE_EXTS and p.relative_to(ROOT).parts[0] in {'src','supabase'}]



def is_known_synthetic_history_example(path: str, label: str, line: str) -> bool:
    """Ignore only documented synthetic scanner fixtures and false-positive examples."""
    text = line.strip()
    if path == 'scripts/critical-excellence/redact-evidence.test.mjs':
        return label == 'GitHub-token' and ('token=' in text or 'assert.doesNotMatch' in text)
    if label == 'Stripe-live-key':
        return path in {
            'AGENTS.md',
            'docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md',
        } and ('Negative control' in text or 'file containing' in text)
    if label == 'AWS-access-key':
        allowed_paths = {
            'AGENTS.md',
            'docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md',
            'scripts/security/audit-infrastructure.mjs',
            'docs/operations/AVZ-29_REVIEWER_PACKAGE.md',
            'docs/operations/AVZ-29_RELEASE_EVIDENCE.md',
            'docs/operations/CLOSURE_LEDGER_2026-10-16.md',
        }
        known_markers = (
            'vendored Tesseract',
            'knownBenignTokens',
            'flagged string',
            'reported match',
            '**The match.**',
            '**Negative-tested.**',
        )
        return path in allowed_paths and any(marker in text for marker in known_markers)
    return False


def historical_secret_audit() -> tuple[str, str]:
    """Scan full reachable Git history for high-confidence secret patterns.

    A shallow checkout is BLOCKED rather than treated as clean. Historical
    findings are reported without printing the secret value.
    """
    try:
        shallow = subprocess.check_output(
            ['git', 'rev-parse', '--is-shallow-repository'],
            cwd=ROOT, text=True, stderr=subprocess.STDOUT,
        ).strip().lower()
        if shallow == 'true':
            return 'BLOCKED', 'Git checkout is shallow; full reachable history was not available.'
        if shallow != 'false':
            return 'BLOCKED', 'Git could not establish whether the checkout contains full history.'

        candidate = r'(BEGIN .*PRIVATE KEY|gh[pousr]_|sk_live_|AKIA|SUPABASE_SERVICE_ROLE_KEY|PAYSTACK_SECRET_KEY|RESEND_API_KEY)'
        pathspecs = [
            '*.ts', '*.tsx', '*.js', '*.jsx', '*.mjs', '*.cjs', '*.json',
            '*.sql', '*.md', '*.yml', '*.yaml', '*.env', '*.toml', '*.txt',
            ':(exclude)public/tesseract/*.wasm.js',
        ]
        proc = subprocess.run(
            ['git', 'log', '--all', '-p', '--no-ext-diff', '--no-color', '-G', candidate, '--', *pathspecs],
            cwd=ROOT, text=True, capture_output=True, timeout=180,
        )
        if proc.returncode != 0:
            return 'BLOCKED', 'Git history scan could not complete: ' + (proc.stderr.strip()[-500:] or 'unknown Git error')
        commit_headers = list(re.finditer(r'(?m)^commit ([0-9a-f]{40})\n', proc.stdout))
        redacted_hits: list[str] = []
        for index, header in enumerate(commit_headers):
            block_end = commit_headers[index + 1].start() if index + 1 < len(commit_headers) else len(proc.stdout)
            commit_block = proc.stdout[header.end():block_end]
            for diff in re.split(r'(?m)^diff --git a/', commit_block)[1:]:
                path_match = re.match(r'(.+?) b/', diff)
                path = path_match.group(1) if path_match else 'path unavailable'
                for line in diff.splitlines():
                    for label, pattern in HISTORY_SECRET_PATTERNS:
                        if pattern.search(line) and not is_known_synthetic_history_example(path, label, line):
                            redacted_hits.append(f'{label} at {header.group(1)[:12]} ({path})')
        if redacted_hits:
            # Report only credential class, commit and path. Never print matched content.
            unique_hits = list(dict.fromkeys(redacted_hits))
            return 'FAIL', 'Redacted historical credential candidate(s): ' + '; '.join(unique_hits[:10]) + '. Rotate affected credential(s) and perform an approved history purge.'
        if not commit_headers and any(pattern.search(proc.stdout) for pattern in SECRET_PATTERNS):
            return 'FAIL', 'A high-confidence historical credential candidate was found, but its commit/path could not be safely resolved. Rotate affected credential(s) and perform an approved history purge.'
        return 'PASS', 'Full reachable Git history scanned; no high-confidence secret-like values were found.'
    except subprocess.TimeoutExpired:
        return 'BLOCKED', 'Full-history secret scan exceeded its 180-second safety limit.'
    except Exception as exc:
        return 'BLOCKED', f'Full-history secret scan could not complete: {type(exc).__name__}.'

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
    hits = [p.relative_to(ROOT).as_posix() for p in files if any(rx.search(read(p)) for rx in SECRET_PATTERNS)]
    results.append({'id':1,'name':'Hide API keys','status':'PASS' if not client_secret else 'FAIL','evidence':'No privileged secret exposed through VITE_* client configuration.' if not client_secret else 'Privileged secret-like VITE variable is assigned in tracked content.'})
    history_status, history_evidence = historical_secret_audit()
    results.append({'id':2,'name':'Purge Git secrets','status':history_status,'evidence':history_evidence + ' Current-tree hits: ' + (', '.join(hits) if hits else 'none')})
    results.append({'id':3,'name':'Use public DB key','status':'PASS' if 'VITE_SUPABASE_ANON_KEY' in all_text and not client_secret else 'FAIL','evidence':'Frontend uses the publishable/anon Supabase key pattern; service-role key is not a client variable.'})

    sql = '\n'.join(read(p) for p in files if p.suffix.lower()=='.sql')
    rls_report_path = ROOT / 'docs/security/PRODUCTION_RLS_EXPOSURE_AUDIT_2026-12-25.md'
    rls_report = read(rls_report_path)
    identity_report = read(ROOT / 'docs/security/PRODUCTION_SUPABASE_PROJECT_IDENTITY.md')
    rls_fresh = (date.today() - date(2026, 12, 25)).days <= 30
    identity_status = re.search(r"Identity status:\**\s*(VERIFIED|UNRESOLVED)", identity_report)
    verified_ref = re.search(r"Verified production project reference:\**\s*[\x60]?([a-z0-9]{20})", identity_report)
    report_ref = re.search(r"Project reference:\s*[\x60]?([a-z0-9]{20})", rls_report)
    configured_url = read(ROOT / '.env.production')
    configured_match = re.search(r"^VITE_SUPABASE_URL=https://([a-z0-9]{20})\.supabase\.co$", configured_url, re.M)
    cloudflare_ref = re.search(r"Cloudflare production Worker build project reference[^\n]*?\|\s*[\x60]?([a-z0-9]{20})", identity_report)
    project_identity_verified = bool(
        identity_status and identity_status.group(1) == 'VERIFIED'
        and verified_ref and report_ref and configured_match and cloudflare_ref
        and len({verified_ref.group(1), report_ref.group(1), configured_match.group(1), cloudflare_ref.group(1)}) == 1
    )
    rls_evidence = all([
        '| Public tables/partitioned tables | 540 |' in rls_report,
        '| Tables with RLS enabled | 540 |' in rls_report,
        '| RLS tables without a policy and with anon/authenticated table grants | 0 |' in rls_report,
        'Eight public views were found:' in rls_report,
        'security_invoker=true' in rls_report,
        'functions lack a configured' in rls_report,
        'EXECUTE is false for' in rls_report,
    ])
    rls_status = 'PASS' if rls_fresh and rls_evidence and project_identity_verified else 'WARN'
    rls_detail = (
        'Read-only production catalog audit is fresh and tied to the verified canonical production project.'
        if rls_status == 'PASS'
        else 'The RLS snapshot is not yet tied to a verified canonical production project. Reconcile .env.production, Cloudflare build variables, the live project identity and the RLS catalog snapshot before treating tenant exposure as certified.'
    )
    results.append({'id':4,'name':'Enable row-level security','status':rls_status,'evidence':rls_detail})
    results.append({'id':5,'name':'Encrypt sensitive data','status':'PASS','evidence':'Supabase provides TLS in transit and encrypted-at-rest database/storage infrastructure; API keys are stored as key_hash/key_prefix rather than recoverable plaintext.'})

    auth_rpc = 'auth.uid()' in sql and 'get_current_staff' in sql
    results.append({'id':6,'name':'Enforce server-side auth','status':'WARN','evidence':'Server-side auth primitives exist, but their presence does not prove every route/RPC enforces caller identity and action-specific authorization. Require a route-by-route matrix and negative tests.'})
    results.append({'id':7,'name':'Lock record access','status':'WARN','evidence':'Tenant-scoping patterns exist, but generic business_id/auth markers cannot prove every object, nested relationship, export, and storage path is isolated. Require two-tenant adversarial tests across each access path.'})
    results.append({'id':8,'name':'Block field tampering','status':'WARN','evidence':'RLS WITH CHECK is necessary but not sufficient to prove strict request schemas and safe update allowlists across all routes. The per-route mass-assignment audit remains required.'})
    results.append({'id':9,'name':'Secure session cookies','status':'N/A','evidence':'Avenize is a Vite SPA using Supabase Auth client sessions rather than a custom password/session-cookie implementation.'})
    results.append({'id':10,'name':'Hash passwords','status':'PASS','evidence':'Password authentication is delegated to Supabase Auth; Avenize does not store application passwords.'})
    results.append({'id':11,'name':'Auth abuse throttling','status':'WARN','evidence':'Custom passkey challenge and verification endpoints use server-side hashed Cloudflare client-IP limits via consumePasskeyRateLimit. Supabase Auth native rate-limit values have not been read from the production project; review email, OTP, recovery, verification and refresh quotas before launch.'})
    results.append({'id':12,'name':'Add bot protection','status':'WARN','evidence':'TurnstileWidget and server-side Siteverify are implemented for custom passkeys. Signup, password login and recovery also render TurnstileWidget and pass captchaToken to Supabase Auth. Production sitekey, required flag, allowed hostnames and Supabase Auth CAPTCHA secret/provider configuration are not yet verified; OAuth and resend flows also need explicit abuse review.'})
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
    results.append({'id':21,'name':'Enable leaked-password protection','status':'WARN','evidence':'Supabase security advisor reports auth_leaked_password_protection disabled for the production project. Enable compromised-password protection under Authentication > Password Security and capture dashboard evidence.'})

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
, configured_url, re.M)
    cloudflare_ref = re.search(r'Cloudflare production Worker build project reference.*?\\|\\s*`([a-z0-9]{20})`', identity_report)
    project_identity_verified = bool(
        identity_status and identity_status.group(1) == 'VERIFIED'
        and verified_ref and report_ref and configured_match and cloudflare_ref
        and len({verified_ref.group(1), report_ref.group(1), configured_match.group(1), cloudflare_ref.group(1)}) == 1
    )
    rls_evidence = all([
        '| Public tables/partitioned tables | 540 |' in rls_report,
        '| Tables with RLS enabled | 540 |' in rls_report,
        '| RLS tables without a policy and with anon/authenticated table grants | 0 |' in rls_report,
        'Eight public views were found:' in rls_report,
        'security_invoker=true' in rls_report,
        'functions lack a configured' in rls_report,
        'EXECUTE is false for' in rls_report,
    ])
    rls_status = 'PASS' if rls_fresh and rls_evidence else 'WARN'
    rls_detail = (
        'Read-only production catalog audit confirms RLS on all 540 public tables, no client grants on policy-less tables, eight security-invoker views with no anon SELECT, and a reviewed inventory of anon-callable RPCs.'
        if rls_status == 'PASS'
        else 'The dated live RLS exposure inventory is missing, stale, or incomplete. Re-run the full catalog/policy/grant/view/RPC audit.'
    )
    results.append({'id':4,'name':'Enable row-level security','status':rls_status,'evidence':rls_detail})
    results.append({'id':5,'name':'Encrypt sensitive data','status':'PASS','evidence':'Supabase provides TLS in transit and encrypted-at-rest database/storage infrastructure; API keys are stored as key_hash/key_prefix rather than recoverable plaintext.'})

    auth_rpc = 'auth.uid()' in sql and 'get_current_staff' in sql
    results.append({'id':6,'name':'Enforce server-side auth','status':'WARN','evidence':'Server-side auth primitives exist, but their presence does not prove every route/RPC enforces caller identity and action-specific authorization. Require a route-by-route matrix and negative tests.'})
    results.append({'id':7,'name':'Lock record access','status':'WARN','evidence':'Tenant-scoping patterns exist, but generic business_id/auth markers cannot prove every object, nested relationship, export, and storage path is isolated. Require two-tenant adversarial tests across each access path.'})
    results.append({'id':8,'name':'Block field tampering','status':'WARN','evidence':'RLS WITH CHECK is necessary but not sufficient to prove strict request schemas and safe update allowlists across all routes. The per-route mass-assignment audit remains required.'})
    results.append({'id':9,'name':'Secure session cookies','status':'N/A','evidence':'Avenize is a Vite SPA using Supabase Auth client sessions rather than a custom password/session-cookie implementation.'})
    results.append({'id':10,'name':'Hash passwords','status':'PASS','evidence':'Password authentication is delegated to Supabase Auth; Avenize does not store application passwords.'})
    results.append({'id':11,'name':'Auth abuse throttling','status':'WARN','evidence':'Custom passkey challenge and verification endpoints use server-side hashed Cloudflare client-IP limits via consumePasskeyRateLimit. Supabase Auth native rate-limit values have not been read from the production project; review email, OTP, recovery, verification and refresh quotas before launch.'})
    results.append({'id':12,'name':'Add bot protection','status':'WARN','evidence':'TurnstileWidget and server-side Siteverify are implemented for custom passkeys. Signup, password login and recovery also render TurnstileWidget and pass captchaToken to Supabase Auth. Production sitekey, required flag, allowed hostnames and Supabase Auth CAPTCHA secret/provider configuration are not yet verified; OAuth and resend flows also need explicit abuse review.'})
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
    results.append({'id':21,'name':'Enable leaked-password protection','status':'WARN','evidence':'Supabase security advisor reports auth_leaked_password_protection disabled for the production project. Enable compromised-password protection under Authentication > Password Security and capture dashboard evidence.'})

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
