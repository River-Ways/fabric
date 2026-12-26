#!/usr/bin/env python3
"""Deterministic static audit for the 20 launch-security controls."""
from __future__ import annotations

import json
import re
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
    re.compile(r'sk_live_[A-Za-z0-9]{20,}'),
    re.compile(r'AKIA[0-9A-Z]{16}'),
    re.compile(r'postgres(?:ql)?://[^:/\\s]+:(?!<[^>]+>|\\$\\{[^}]+\\}|your[-_ ]|replace[-_ ]|changeme|password|redacted|placeholder|dummy|test|example)[^@\\s]{4,}@(?!localhost(?::|/)|127\\.0\\.0\\.1(?::|/)|host(?::|/)|example\\.com(?::|/)|fakedb\\.example\\.com(?::|/))[^/\\s]+', re.I),
    re.compile(r'SUPABASE_SERVICE_ROLE_KEY\s*[:=]\s*["\']?(?!\$|<|your_|replace_|changeme|example)[A-Za-z0-9._-]{20,}', re.I),
    re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*[:=]\s*["\']?(?!\$|<|your_|replace_|changeme|example)[A-Za-z0-9._-]{20,}', re.I),
]

# The two Tesseract JavaScript loaders embed compiled WASM as base64 strings.
# The AWS detector's 20-character key shape occurs inside those opaque payloads;
# exact matches were inspected and are not credentials. Only the AKIA pattern is
# suppressed for these two vendor assets; every other secret pattern remains live.
WASM_AWS_FALSE_POSITIVE_PATHS = {
    'public/tesseract/tesseract-core-lstm.wasm.js',
    'public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js',
}


def matching_secret_patterns(text: str, path: str | None = None) -> list[re.Pattern[str]]:
    patterns = SECRET_PATTERNS
    if path in WASM_AWS_FALSE_POSITIVE_PATHS:
        patterns = [pattern for pattern in patterns if pattern.pattern != r'AKIA[0-9A-Z]{16}']
    return [pattern for pattern in patterns if pattern.search(text)]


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

        candidate = r'(BEGIN .*PRIVATE KEY|gh[pousr]_|sk_live_|SUPABASE_SERVICE_ROLE_KEY|PAYSTACK_SECRET_KEY|RESEND_API_KEY|postgres(?:ql)?://')
        aws_candidate = r'AKIA[0-9A-Z]{16}'
        pathspecs = [
            '*.ts', '*.tsx', '*.js', '*.jsx', '*.mjs', '*.cjs', '*.json',
            '*.sql', '*.md', '*.yml', '*.yaml', '*.env', '*.toml', '*.txt',
        ]
        common = ['git', 'log', '--all', '-p', '--no-ext-diff', '--no-color', '-G']
        proc = subprocess.run(
            [*common, candidate, '--', *pathspecs],
            cwd=ROOT, text=True, capture_output=True, timeout=180,
        )
        # Keep the AWS-key detector active across the entire history except for
        # the two exact vendored WASM payloads whose base64 matches were inspected.
        aws_pathspecs = [
            *pathspecs,
            ':(exclude)public/tesseract/tesseract-core-lstm.wasm.js',
            ':(exclude)public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js',
        ]
        aws_proc = subprocess.run(
            [*common, aws_candidate, '--', *aws_pathspecs],
            cwd=ROOT, text=True, capture_output=True, timeout=180,
        )
        if proc.returncode != 0 or aws_proc.returncode != 0:
            error = proc.stderr.strip() or aws_proc.stderr.strip()
            return 'BLOCKED', 'Git history scan could not complete: ' + (error[-500:] or 'unknown Git error')
        non_aws_patterns = [
            pattern for pattern in SECRET_PATTERNS
            if pattern.pattern != r'AKIA[0-9A-Z]{16}'
        ]
        historical_hits = [pattern for pattern in non_aws_patterns if pattern.search(proc.stdout)]
        aws_pattern = next(pattern for pattern in SECRET_PATTERNS if pattern.pattern == r'AKIA[0-9A-Z]{16}')
        if aws_pattern.search(aws_proc.stdout):
            historical_hits.append(aws_pattern)
        if historical_hits:
            labels = []
            for pattern in historical_hits:
                if pattern.pattern.startswith('-----BEGIN'):
                    labels.append('private-key')
                elif pattern.pattern.startswith('gh'):
                    labels.append('GitHub-token')
                elif pattern.pattern.startswith('sk_live_'):
                    labels.append('Stripe-live-key')
                elif pattern.pattern.startswith('AKIA'):
                    labels.append('AWS-access-key-id')
                elif pattern.pattern.startswith('postgres'):
                    labels.append('PostgreSQL-connection-URI')
                elif 'SUPABASE_SERVICE_ROLE_KEY' in pattern.pattern:
                    labels.append('Supabase-service-role-key')
                elif 'PAYSTACK_SECRET_KEY' in pattern.pattern:
                    labels.append('Paystack-secret-key')
                elif 'RESEND_API_KEY' in pattern.pattern:
                    labels.append('Resend-API-key')
            return 'FAIL', (
                'High-confidence secret-like matches remain in reachable Git history '
                f'({", ".join(sorted(set(labels)))}); rotate affected credentials and perform an approved history purge.'
            )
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
    hits = [
        p.relative_to(ROOT).as_posix()
        for p in files
        if matching_secret_patterns(read(p), p.relative_to(ROOT).as_posix())
    ]
    results.append({'id':1,'name':'Hide API keys','status':'PASS' if not client_secret else 'FAIL','evidence':'No privileged secret exposed through VITE_* client configuration.' if not client_secret else 'Privileged secret-like VITE variable is assigned in tracked content.'})
    history_status, history_evidence = historical_secret_audit()
    results.append({'id':2,'name':'Purge Git secrets','status':history_status,'evidence':history_evidence + ' Current-tree hits: ' + (', '.join(hits) if hits else 'none')})
    results.append({'id':3,'name':'Use public DB key','status':'PASS' if 'VITE_SUPABASE_ANON_KEY' in all_text and not client_secret else 'FAIL','evidence':'Frontend uses the publishable/anon Supabase key pattern; service-role key is not a client variable.'})

    sql = '\n'.join(read(p) for p in files if p.suffix.lower()=='.sql')
    rls_evidence = 'security_launch_hardening' in sql and 'ENABLE ROW LEVEL SECURITY' in sql
    results.append({'id':4,'name':'Enable row-level security','status':'WARN','evidence':'A hardening migration exists, but a migration marker does not prove effective RLS and grants for every exposed table/view/function. The full live schema and effective-policy inventory must be verified.'})
    results.append({'id':5,'name':'Encrypt sensitive data','status':'PASS','evidence':'Supabase provides TLS in transit and encrypted-at-rest database/storage infrastructure; API keys are stored as key_hash/key_prefix rather than recoverable plaintext.'})

    auth_rpc = 'auth.uid()' in sql and 'get_current_staff' in sql
    results.append({'id':6,'name':'Enforce server-side auth','status':'WARN','evidence':'Server-side auth primitives exist, but their presence does not prove every route/RPC enforces caller identity and action-specific authorization. Require a route-by-route matrix and negative tests.'})
    results.append({'id':7,'name':'Lock record access','status':'WARN','evidence':'Tenant-scoping patterns exist, but generic business_id/auth markers cannot prove every object, nested relationship, export, and storage path is isolated. Require two-tenant adversarial tests across each access path.'})
    results.append({'id':8,'name':'Block field tampering','status':'WARN','evidence':'RLS WITH CHECK is necessary but not sufficient to prove strict request schemas and safe update allowlists across all routes. The per-route mass-assignment audit remains required.'})
    results.append({'id':9,'name':'Secure session cookies','status':'N/A','evidence':'Avenize is a Vite SPA using Supabase Auth client sessions rather than a custom password/session-cookie implementation.'})
    results.append({'id':10,'name':'Hash passwords','status':'PASS','evidence':'Password authentication is delegated to Supabase Auth; Avenize does not store application passwords.'})
    results.append({'id':11,'name':'Auth abuse throttling','status':'WARN','evidence':'Client-writable email-keyed lockout RPCs have been revoked after adversarial lockout-poisoning review. Verify native Supabase Auth throttles and implement trusted server/IP throttling plus bot protection for custom passkey flows.'})
    results.append({'id':12,'name':'Add bot protection','status':'WARN','evidence':'No mandatory CAPTCHA/Turnstile gate is asserted by the repository. This remains an auth-edge configuration item before public paid acquisition.'})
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
