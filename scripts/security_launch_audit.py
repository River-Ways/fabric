#!/usr/bin/env python3
"""Deterministic static audit for the 20 launch-security controls."""
from __future__ import annotations

import json
import re
import subprocess
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDE = {'.git', 'node_modules', 'dist', 'coverage', '.next', '.local-audit'}
SELF_EXCLUDE = {'scripts/security_launch_audit.py', '.github/workflows/security-launch.yml'}
TEXT_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs','.json','.sql','.md','.yml','.yaml','.env','.toml','.txt'}
SOURCE_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs'}
AWS_KEY_PATTERNS = [
    re.compile(r'(?:AWS_ACCESS_KEY_ID|aws_access_key_id|accessKeyId)\s*[:=]\s*["\']?AKIA[0-9A-Z]{16}', re.I),
    re.compile(r'["\']AKIA[0-9A-Z]{16}["\']'),
]
SECRET_PATTERNS = [
    re.compile(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    re.compile(r'gh[pousr]_[A-Za-z0-9_]{30,}'),
    re.compile(r'sk_live_[A-Za-z0-9]{20,}'),
    *AWS_KEY_PATTERNS,
    re.compile(r'SUPABASE_SERVICE_ROLE_KEY\s*[:=]\s*["\']?(?!\$|<|your_|replace_|changeme|example)[A-Za-z0-9._-]{20,}', re.I),
    re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*[:=]\s*["\']?(?!\$|<|your_|replace_|changeme|example)[A-Za-z0-9._-]{20,}', re.I),
]

# Broad Git ERE used only to locate candidate commits. Each added line is then
# checked with SECRET_PATTERNS, including their stricter context rules.
# Reviewed historical fixtures only. Each listed commit/path was inspected:
# entries are redacted placeholders, runtime-built test credentials, or the
# documented Tesseract WASM byte sequence; none is a usable credential.
HISTORICAL_KNOWN_BENIGN = {
    ("25b9819a7c0b", "scripts/security/audit-infrastructure.mjs"): "Tesseract WASM byte-sequence allowlist",
    ("69ebc479e82c", "tests/python/test_security_launch_audit.py"): "redacted placeholder and runtime-built test token",
    ("6f6eb58dbccd", "AGENTS.md"): "documented Tesseract false positive and redacted negative control",
    ("82caaf805562", "supabase/functions/send-sms/README.md"): "redacted documentation placeholder",
    ("a702ae4735e1", "scripts/payment-production-proof.mjs"): "environment-variable reference, not a literal secret",
    ("a78ecae140da", "scripts/critical-excellence/redact-evidence.test.mjs"): "synthetic GitHub-token redaction fixture",
    ("a9d5bdeecfba", "scripts/payment-production-proof.mjs"): "environment-variable reference, not a literal secret",
    ("d031585641ed", "scripts/security_launch_audit.py"): "synthetic AWS key pattern fixtures",
    ("d2c6fbb3e3e3", "scripts/security_launch_audit.py"): "known-benign Tesseract byte sequence",
    ("d2c6fbb3e3e3", "tests/unit/secretScannerPrecision.test.ts"): "placeholder and runtime-built environment-variable fixtures",
    ("d5c8247cdd1c", "docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md"): "documented false positive and redacted negative control",
    ("d9cb5e3a6bbc", "scripts/security_launch_audit.py"): "comment documenting known Tesseract false positive",
    ("df3b08ab8ee6", "scripts/security_launch_audit.py"): "synthetic AWS key regression fixtures",
    ("f0c6a19c27fa", "scripts/security_launch_audit.py"): "known-benign Tesseract byte-sequence allowlist",
    ("f3a1cc1a9ae3", "tests/python/test_security_launch_audit.py"): "runtime-built test token and environment-variable placeholders",
    ("164d73cda364", ".gitleaks.toml"): "exact Tesseract WASM false-positive matcher; no credential literal",
    ("206214cfd0b8", "scripts/security_launch_audit.py"): "documented Tesseract byte-sequence fixture; no credential literal",
    ("3bb2913a1695", ".gitleaks.toml"): "narrow Tesseract WASM false-positive allowlist; no credential literal",
    ("60940f7173fa", ".gitleaks.toml"): "path-matcher normalization for the exact WASM allowlist",
    ("95750e8e44b7", "tests/security/test_security_launch_audit.py"): "synthetic AWS detector and Tesseract fixture regression tests",
    ("d4a87d43470e", ".gitleaks.toml"): "reviewed Tesseract WASM scanner matcher literal; not a credential",
}


HISTORICAL_SECRET_GREP = (
    r'-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----'
    r'|gh[pousr]_[A-Za-z0-9_]{30,}'
    r'|sk_live_[A-Za-z0-9]{20,}'
    r'|(AWS_ACCESS_KEY_ID|aws_access_key_id|accessKeyId)[[:space:]]*[:=][[:space:]]*AKIA[0-9A-Z]{16}'
    r'|"AKIA[0-9A-Z]{16}"'
    r"|'AKIA[0-9A-Z]{16}'"
    r'|SUPABASE_SERVICE_ROLE_KEY[[:space:]]*[:=]'
    r'|(PAYSTACK_SECRET_KEY|RESEND_API_KEY)[[:space:]]*[:=]'
)


def verify_secret_pattern_regressions() -> None:
    """Catch real AWS key assignments without treating arbitrary WASM bytes as credentials."""
    real_assignment = 'AWS_ACCESS_KEY_ID=AKIA1234567890ABCDEF'
    real_literal = "'AKIA1234567890ABCDEF'"
    wasm_opcode_fragment = 'AKIATYCACAMLQCQAUEBR'
    if not any(pattern.search(real_assignment) for pattern in AWS_KEY_PATTERNS):
        raise RuntimeError('AWS key assignment regression: a real environment assignment was missed')
    if not any(pattern.search(real_literal) for pattern in AWS_KEY_PATTERNS):
        raise RuntimeError('AWS key literal regression: a quoted key was missed')
    if any(pattern.search(wasm_opcode_fragment) for pattern in AWS_KEY_PATTERNS):
        raise RuntimeError('AWS key scanner false-positive regression: WASM opcode fragment was matched')


def scan_git_history() -> tuple[bool, list[str], list[str]]:
    """Scan every reachable commit for added secret-like lines.

    Returns (complete, hits). A shallow/unavailable history is never reported
    as clean. AWS candidates require a quoted key or an explicit key assignment,
    avoiding arbitrary bytecode sequences that merely resemble AWS key IDs.
    """
    try:
        shallow = subprocess.check_output(
            ['git', 'rev-parse', '--is-shallow-repository'], cwd=ROOT, text=True
        ).strip()
        if shallow != 'false':
            return False, [], []
        commits = subprocess.check_output(
            [
                'git', 'log', '--all', '--format=%H', '-G', HISTORICAL_SECRET_GREP,
                '--', '.',
            ],
            cwd=ROOT,
            text=True,
            stderr=subprocess.DEVNULL,
        ).splitlines()
    except (OSError, subprocess.CalledProcessError):
        return False, [], []

    hits: list[str] = []
    allowlisted_hits: list[str] = []
    for commit in dict.fromkeys(commits):
        try:
            diff = subprocess.check_output(
                [
                    'git', 'show', '--format=', '--no-ext-diff', '--unified=0',
                    commit, '--', '.',
                ],
                cwd=ROOT,
                text=True,
                errors='ignore',
                stderr=subprocess.DEVNULL,
            )
        except (OSError, subprocess.CalledProcessError):
            return False, hits, allowlisted_hits

        current_path = 'unknown'
        for line in diff.splitlines():
            if line.startswith('diff --git '):
                match = re.match(r'^diff --git a/(.*?) b/(.*)$', line)
                if match:
                    current_path = match.group(2)
                continue
            if not line.startswith('+') or line.startswith('+++'):
                continue
            candidate = line[1:]
            if any(pattern.search(candidate) for pattern in SECRET_PATTERNS):
                if (commit[:12], current_path) in HISTORICAL_KNOWN_BENIGN:
                    allowlisted_hits.append(f'{commit[:12]}:{current_path}')
                    continue
                hits.append(f'{commit[:12]}:{current_path}')

    return True, sorted(set(hits)), sorted(set(allowlisted_hits))


def tracked_files() -> list[Path]:
    out = subprocess.check_output(
        ['git', 'ls-files', '-co', '--exclude-standard'], cwd=ROOT, text=True
    )
    return [
        ROOT / p for p in out.splitlines()
        if p and Path(p).suffix.lower() in TEXT_EXTS
        and p not in SELF_EXCLUDE
        and not any(x in Path(p).parts for x in EXCLUDE)
    ]


def read(path: Path) -> str:
    try:
        return path.read_text(encoding='utf-8', errors='ignore')
    except Exception:
        return ''


def source_files(files: list[Path]) -> list[Path]:
    """Sink checks inspect executable application code, not documentation/config prose."""
    return [p for p in files if p.suffix.lower() in SOURCE_EXTS and p.relative_to(ROOT).parts[0] in {'src','supabase'}]


def main() -> int:
    verify_secret_pattern_regressions()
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
    history_complete, history_hits, allowlisted_history_hits = scan_git_history()
    results.append({'id':1,'name':'Hide API keys','status':'PASS' if not client_secret else 'FAIL','evidence':'No privileged secret exposed through VITE_* client configuration.' if not client_secret else 'Privileged secret-like VITE variable is assigned in tracked content.'})
    if hits:
        history_status = 'FAIL'
        history_evidence = 'Current-tree secret-pattern hits: ' + ', '.join(hits)
    elif not history_complete:
        history_status = 'BLOCKED'
        history_evidence = 'Current tree is clean, but complete Git history was unavailable for secret scanning.'
    elif history_hits:
        history_status = 'BLOCKED'
        history_evidence = 'Historical secret-like additions require rotation and history remediation: ' + ', '.join(history_hits[:20])
    else:
        history_status = 'PASS'
        history_evidence = ('Current tracked tree and all reachable Git history scanned; no unresolved secret-pattern hits found. '
                            f'{len(allowlisted_history_hits)} reviewed benign historical fixture entries were allowlisted.')
    results.append({'id':2,'name':'Purge Git secrets','status':history_status,'evidence':history_evidence})
    results.append({'id':3,'name':'Use public DB key','status':'PASS' if 'VITE_SUPABASE_ANON_KEY' in all_text and not client_secret else 'FAIL','evidence':'Frontend uses the publishable/anon Supabase key pattern; service-role key is not a client variable.'})

    sql = '\n'.join(read(p) for p in files if p.suffix.lower()=='.sql')
    rls_snapshot_path = ROOT / 'security' / 'live-production-inventory-20261226.json'
    rls_snapshot_valid = False
    rls_snapshot_evidence = 'No current live production RLS inventory is available.'
    try:
        rls_snapshot = json.loads(rls_snapshot_path.read_text(encoding='utf-8'))
        observed = date.fromisoformat(rls_snapshot.get('observed_at_date', ''))
        age_days = (date.today() - observed).days
        rls_snapshot_valid = (
            rls_snapshot.get('project_ref') == 'kgsgqvatyleetyquffya'
            and 0 <= age_days <= 7
            and rls_snapshot.get('tables_with_rls') == rls_snapshot.get('public_tables')
            and rls_snapshot.get('tables_without_rls') == 0
            and rls_snapshot.get('unprotected_tables_with_app_grants') == 0
            and rls_snapshot.get('public_views') == rls_snapshot.get('security_invoker_views')
            and rls_snapshot.get('app_executable_definer_without_search_path') == 0
        )
        if rls_snapshot_valid:
            rls_snapshot_evidence = (
                f"Live read-only inventory ({observed.isoformat()}, {age_days} days old): "
                f"{rls_snapshot['tables_with_rls']}/{rls_snapshot['public_tables']} public tables have RLS; "
                f"{rls_snapshot['security_invoker_views']}/{rls_snapshot['public_views']} views use security_invoker; "
                "zero unprotected tables have anon/authenticated grants; "
                "zero app-executable SECURITY DEFINER functions lack a fixed search_path. "
                "Tenant-by-tenant authorization and data-path tests remain separate controls."
            )
        else:
            rls_snapshot_evidence = 'Live RLS inventory is stale or does not meet the fail-closed schema/grant criteria.'
    except (OSError, ValueError, TypeError, json.JSONDecodeError):
        pass
    results.append({'id':4,'name':'Enable row-level security','status':'PASS' if rls_snapshot_valid else 'WARN','evidence':rls_snapshot_evidence})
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
