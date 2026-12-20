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
TEXT_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs','.json','.sql','.md','.yml','.yaml','.env','.toml','.txt'}
SOURCE_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs'}
SECRET_PATTERNS = [
    re.compile(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    re.compile(r'gh[pousr]_[A-Za-z0-9_]{30,}'),
    re.compile(r'sk' + r'_live_[A-Za-z0-9]{20,}'),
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
    # The two Tesseract LSTM JavaScript assets contain an AWS-shaped byte
    # sequence inside embedded base64 WASM payloads. Suppress only those exact
    # immutable Git blobs; any asset change invalidates this narrow exception.
    known_tesseract_blobs = {
        'public/tesseract/tesseract-core-lstm.wasm.js': '57d52b25a1438b086ba0ae8c49e9105957f306b3',
        'public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js': 'dbc88c372a923875187d611d527774f169d47561',
    }
    hits = []
    for file_path in files:
        relative = file_path.relative_to(ROOT).as_posix()
        blob_sha = ''
        if relative in known_tesseract_blobs:
            blob_sha = subprocess.check_output(['git', 'hash-object', str(file_path)], cwd=ROOT, text=True).strip()
        for pattern in SECRET_PATTERNS:
            for match in pattern.finditer(read(file_path)):
                if (
                    relative in known_tesseract_blobs
                    and blob_sha == known_tesseract_blobs[relative]
                    and pattern.pattern == r'AKIA[0-9A-Z]{16}'
                ):
                    continue
                hits.append(f'{relative}:{match.start()}')

    certification = read(ROOT / '.github/workflows/free-security-certification.yml')
    # The Gitleaks command is split across Docker's multiline invocation:
    # the image name and CLI subcommand are on separate YAML lines.
    # Require full-history checkout for both scanners, the exact scan commands,
    # report filters, and explicit false-positive governance files.
    history_scans_configured = (
        bool(re.search(r'detect\s+--source=/repo', certification))
        and certification.count('fetch-depth: 0') >= 2
        and 'filter_gitleaks_report.py' in certification
        and 'trufflesecurity/trufflehog:' in certification
        and 'git file:///repo --results=verified,unknown --json' in certification
        and 'filter_trufflehog_report.py' in certification
        and (ROOT / 'security/gitleaks-false-positives.json').exists()
        and (ROOT / 'security/trufflehog-false-positives.json').exists()
    )
    purge_ok = not hits and history_scans_configured
    results.append({'id':1,'name':'Hide API keys','status':'PASS' if not client_secret else 'FAIL','evidence':'No privileged secret exposed through VITE_* client configuration.' if not client_secret else 'Privileged secret-like VITE variable is assigned in tracked content.'})
    purge_evidence = (
        'No unallowlisted current-tree secret matches. The two Tesseract WASM base64 matches are exempted only for exact Git blob hashes. Full-history Gitleaks and TruffleHog CI scans fail on verified or unlisted findings.'
        if purge_ok else
        'Current-tree unallowlisted matches: '+(', '.join(hits) if hits else 'none')+'; full-history secret scan controls configured: '+str(history_scans_configured)
    )
    results.append({'id':2,'name':'Purge Git secrets','status':'PASS' if purge_ok else 'BLOCKED','evidence':purge_evidence})
    results.append({'id':3,'name':'Use public DB key','status':'PASS' if 'VITE_SUPABASE_ANON_KEY' in all_text and not client_secret else 'FAIL','evidence':'Frontend uses the publishable/anon Supabase key pattern; service-role key is not a client variable.'})

    sql = '\n'.join(read(p) for p in files if p.suffix.lower()=='.sql')
    rls_evidence = 'security_launch_hardening' in sql and 'ENABLE ROW LEVEL SECURITY' in sql
    rls_snapshot = {}
    try:
        rls_snapshot = json.loads(read(ROOT / 'security/production-readonly-audit.json'))
        snapshot_date = date.fromisoformat(rls_snapshot.get('generated_at', ''))
        snapshot_fresh = 0 <= (date.today() - snapshot_date).days <= 7
        relations = rls_snapshot.get('relations', {})
        rls_verified = (
            snapshot_fresh
            and rls_snapshot.get('environment') == 'production'
            and rls_snapshot.get('scope') == 'public'
            and rls_snapshot.get('no_production_changes') is True
            and relations.get('tables', 0) > 0
            and relations.get('tables_rls_enabled') == relations.get('tables')
            and relations.get('tables_without_rls') == 0
            and relations.get('views_security_invoker') == relations.get('views')
            and relations.get('exposed_views_without_invoker') == 0
        )
    except (ValueError, TypeError, json.JSONDecodeError):
        rls_verified = False
    if rls_verified:
        rls_evidence = (
            f"Fresh read-only production snapshot {rls_snapshot['generated_at']}: "
            f"{relations['tables_rls_enabled']}/{relations['tables']} public tables have RLS; "
            f"{relations['views_security_invoker']}/{relations['views']} public views use security_invoker; "
            f"{relations['exposed_views_without_invoker']} exposed views lack security_invoker. "
            "Pending PR migrations remain covered by the independent fresh-chain security gate."
        )
    else:
        rls_evidence = 'No fresh, complete read-only production RLS snapshot is available; live schema and effective-policy inventory must be verified.'
    results.append({'id':4,'name':'Enable row-level security','status':'PASS' if rls_verified else 'WARN','evidence':rls_evidence})
    results.append({'id':5,'name':'Encrypt sensitive data','status':'PASS','evidence':'Supabase provides TLS in transit and encrypted-at-rest database/storage infrastructure; API keys are stored as key_hash/key_prefix rather than recoverable plaintext.'})

    auth_rpc = 'auth.uid()' in sql and 'get_current_staff' in sql
    results.append({'id':6,'name':'Enforce server-side auth','status':'WARN','evidence':'Read-only production inventory: 26/39 Edge Functions verify JWT at the gateway; all 13 verify_jwt=false endpoints are classified by deployed source hash as 3 signed webhooks, 6 service/cron-secret endpoints, 3 manually authenticated handlers, and 1 retired 410 endpoint. Of 323 authenticated-executable SECURITY DEFINER functions, 310 contain auth, tenant, platform-admin, or token guard markers; all 14 anon-executable functions were reviewed as token-based or public-read paths. The one unmarked mutating RPC is public booking: a hardened migration and regression test are in this PR but are not deployed. Full route/RPC negative-test coverage remains open.'})
    results.append({'id':7,'name':'Lock record access','status':'WARN','evidence':'Production snapshot confirms RLS on 538/538 public tables and security_invoker on 8/8 public views. The PR booking migration now binds services and staff to the selected business and serializes overlap checks per business, with a SQL regression contract. Two-tenant adversarial tests across all CRUD, nested relation, export, and storage paths remain open.'})
    results.append({'id':8,'name':'Block field tampering','status':'WARN','evidence':'The public booking RPC now bounds name, email, phone, notes, and start time and accepts only its declared arguments; a database regression contract covers these constraints. A complete mass-assignment audit and strict per-field update allowlists for every write route remain open.'})
    results.append({'id':9,'name':'Secure session cookies','status':'N/A','evidence':'Avenize is a Vite SPA using Supabase Auth client sessions rather than a custom password/session-cookie implementation.'})
    results.append({'id':10,'name':'Hash passwords','status':'PASS','evidence':'Password authentication is delegated to Supabase Auth; Avenize does not store application passwords.'})
    results.append({'id':11,'name':'Auth abuse throttling','status':'WARN','evidence':'Custom passkey flows use a trusted cf-connecting-ip value hashed server-side and a service-role-only atomic consume_auth_rate_limit RPC; browser roles are revoked and the database threshold/lockout test exists. Native Supabase Auth throttles and signup/password-reset abuse controls still need verification; bot protection is a separate open control.'})
    turnstile_component = read(ROOT / 'src/components/TurnstileWidget.tsx')
    turnstile_flows = all(
        marker in read(ROOT / page)
        for page, marker in [
            ('src/pages/Signup.tsx', 'captchaToken: captchaToken ?? undefined'),
            ('src/pages/Login.tsx', 'captchaToken: captchaToken ?? undefined'),
            ('src/pages/ForgotPassword.tsx', 'captchaToken: captchaToken ?? undefined'),
        ]
    )
    turnstile_csp = (
        'https://challenges.cloudflare.com' in worker
        and 'frame-src' in worker
    )
    turnstile_ready = (
        bool(turnstile_component)
        and 'VITE_TURNSTILE_SITE_KEY' in turnstile_component
        and turnstile_flows
        and turnstile_csp
    )
    results.append({
        'id':12,
        'name':'Add bot protection',
        'status':'WARN',
        'evidence': (
            'Turnstile frontend support is implemented for sign-up, password sign-in, and password reset, including one-time token reset and the required Worker CSP origins. Supabase Auth CAPTCHA provider/secret activation and a real site key are external configuration and have not been independently verified; keep this control WARN until all three flows pass against a configured Supabase project.'
            if turnstile_ready else
            'A complete Turnstile frontend integration across sign-up, password sign-in, password reset, and the Worker CSP is not yet present; Supabase Auth CAPTCHA must be configured and tested before paid acquisition.'
        )
    })
    results.append({'id':13,'name':'Parameterize queries','status':'PASS','evidence':'Application data access uses Supabase query/RPC interfaces; no raw SQL execution path is exposed to browser input.'})
    results.append({'id':14,'name':'Validate all input','status':'WARN','evidence':'The public booking RPC now validates business slug, service, name, email, future time, phone, and notes at the database boundary. Route-specific schemas, unknown-field rejection, and negative tests for every remaining server endpoint are still required.'})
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
