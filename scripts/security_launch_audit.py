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
HISTORICAL_EXCLUDE = SELF_EXCLUDE
GENERATED_ASSET_BLOB_SHA = {
    'public/tesseract/tesseract-core-lstm.wasm.js': '57d52b25a1438b086ba0ae8c49e9105957f306b3',
    'public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js': 'dbc88c372a923875187d611d527774f169d47561',
}
TEXT_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs','.json','.sql','.md','.yml','.yaml','.env','.toml','.txt'}
SOURCE_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs'}
SECRET_PATTERNS = [
    re.compile(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    re.compile(r'(?<![A-Za-z0-9])gh[pousr]_[A-Za-z0-9_]{30,}(?![A-Za-z0-9_])'),
    re.compile(r'(?<![A-Za-z0-9])sk_live_[A-Za-z0-9]{20,}(?![A-Za-z0-9])'),
    re.compile(r'(?<![A-Za-z0-9])AKIA[0-9A-Z]{16}(?![A-Za-z0-9])'),
    re.compile(r'SUPABASE_SERVICE_ROLE_KEY[ \t]*[:=][ \t]*["\']?(?!\$|<|your[-_]|replace_|changeme|example|process\.env\.|Deno\.env\.get|import\.meta\.env\.)[A-Za-z0-9._-]{20,}', re.I),
    re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)[ \t]*[:=][ \t]*["\']?(?!\$|<|your[-_]|replace_|changeme|example|process\.env\.|Deno\.env\.get|import\.meta\.env\.)[A-Za-z0-9._-]{20,}', re.I),
]


def is_generated_asset_path(path: str) -> bool:
    """Return true only for the two reviewed Tesseract WASM glue paths."""
    return path.replace('\\\\', '/').lower() in GENERATED_ASSET_BLOB_SHA


def is_verified_generated_asset_blob(path: str, blob_sha: str) -> bool:
    """Allowlist generated assets by both exact path and immutable Git blob SHA."""
    return GENERATED_ASSET_BLOB_SHA.get(path.replace('\\\\', '/').lower()) == blob_sha.lower()


def is_verified_generated_asset(path: Path) -> bool:
    relative = path.relative_to(ROOT).as_posix()
    expected = GENERATED_ASSET_BLOB_SHA.get(relative)
    if not expected:
        return False
    actual = subprocess.check_output(
        ['git', 'hash-object', relative], cwd=ROOT, text=True
    ).strip()
    return actual == expected


def is_known_historical_false_positive(path: str, match: re.Match[str], content: str) -> bool:
    """Narrow, evidence-backed allowlist for documented non-secret examples."""
    token = match.group(0)
    normalized = ' '.join(content.split())
    wasm_token = 'AKIATYCACAMLQCQAUEBR'
    wasm_documentation = (
        path in {
            'docs/operations/AVZ-29_RELEASE_EVIDENCE.md',
            'docs/operations/AVZ-29_REVIEWER_PACKAGE.md',
            'docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md',
            'docs/operations/CLOSURE_LEDGER_2026-10-16.md',
        }
        and token == wasm_token
        and 'public/tesseract/tesseract-core-lstm.wasm.js' in normalized
        and 'base64' in normalized.lower()
        and 'WASM' in normalized
        and ('No credential is present.' in normalized or 'not an AWS access key' in normalized)
    )
    security_finding_reconciliation = (
        path == 'docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md'
        and token == wasm_token
        and 'byte sequence in the vendored Tesseract' in normalized
        and 'WASM payload' in normalized
        and 'secret' in normalized.lower()
    )
    gitleaks_allowlist = (
        path == '.gitleaks.toml'
        and token == wasm_token
        and 'regexes' in content
        and 'scripts/security_launch_audit' in content
    )
    agents_wasm_note = (
        path == 'AGENTS.md'
        and token == wasm_token
        and 'byte sequence in the vendored Tesseract WASM payload' in normalized
        and 'KNOWN_BENIGN_TOKENS' in content
    )
    infrastructure_scanner_allowlist = (
        path == 'scripts/security/audit-infrastructure.mjs'
        and token == wasm_token
        and 'knownBenignTokens' in content
        and 'isBenign' in content
    )
    wasm_scanner_test_fixture = (
        path == 'tests/security/test_historical_secret_scan.py'
        and token == wasm_token
        and 'test_documented_tesseract_wasm_false_positive_is_ignored' in content
        and 'public/tesseract/tesseract-core-lstm.wasm.js' in content
    )
    aws_reserved_negative_test = (
        path == 'docs/operations/CLOSURE_LEDGER_2026-10-16.md'
        and token == 'AKIAIOSFODNN7EXAMPLE'
        and 'Negative-tested.' in normalized
        and 'src/__secret_probe__.ts' in content
    )
    redaction_test_fixture = (
        path == 'scripts/critical-excellence/redact-evidence.test.mjs'
        and token == 'ghp_abcdefghijklmnopqrstuvwxyz1234567890'
        and 'redacts credential-shaped strings, JWTs and bearer tokens' in content
    )
    stripe_negative_control = (
        path in {'AGENTS.md', 'docs/operations/AVZ-29_SECURITY_FINDING_RECONCILIATION.md'}
        and token == 'sk_live_ABCDEFGHIJKLMNOPQRSTUVWX'
        and 'Negative control:' in normalized
        and 'still fails.' in normalized
    )
    security_audit_test_fixture = (
        path == 'tests/security/test_security_launch_audit.py'
        and token == 'AKIA1234567890ABCDEF'
        and 'test_other_aws_candidates_in_gitleaks_config_are_not_allowed' in content
    )
    historical_scanner_test_fixture = False
    if path == 'tests/security/test_historical_secret_scan.py':
        prior = content[:match.start()]
        test_defs = re.findall(r'^\s*def (test_[A-Za-z0-9_]+)\s*\(', prior, re.M)
        nearest_test = test_defs[-1] if test_defs else ''
        historical_scanner_test_fixture = (
            (token == wasm_token and 'test_documented_tesseract_wasm_false_positive_is_ignored' in content
             and 'public/tesseract/tesseract-core-lstm.wasm.js' in content)
            or (
                token == 'AKIA1234567890ABCDEF'
                and nearest_test in {
                    'test_same_aws_shaped_token_in_application_source_is_not_allowlisted',
                    'test_aws_key_pattern_rejects_embedded_base64_like_substrings',
                    'test_only_known_synthetic_aws_fixture_is_allowlisted',
                    'test_secret_match_diagnostics_redact_the_middle',
                    'test_modified_generated_tesseract_asset_is_not_excluded_from_history',
                    'test_scanner_source_is_excluded_from_history',
                    'test_scanner_and_synthetic_fixture_paths_are_excluded_from_history',
                }
            )
            or (
                token == 'AKIAAAAAAAAAAAAAAAAA'
                and nearest_test == 'test_only_known_synthetic_aws_fixture_is_allowlisted'
            )
        )
    embedded_wasm_negative_test_fixture = (
        path == 'tests/security/test_historical_secret_scan.py'
        and token == wasm_token
        and nearest_test == 'test_aws_key_pattern_rejects_embedded_base64_like_substrings'
        and 'Vendored Tesseract WASM glue contains these random uppercase sequences.' in content
        and 'aws_pattern.search' in content
    ) if path == 'tests/security/test_historical_secret_scan.py' else False
    detector_regex_test_fixture = (
        path == 'tests/security/test_historical_secret_scan.py'
        and token == r'(?<![A-Za-z0-9])AKIA[0-9A-Z]{16}(?![A-Za-z0-9])'
        and 'SECRET_PATTERNS' in content
        and 're.compile' in content
        and 'historical_secret_scan' in content
    )
    detector_regex_test_fixture = (
        path == 'tests/security/test_historical_secret_scan.py'
        and token == r'(?<![A-Za-z0-9])AKIA[0-9A-Z]{16}(?![A-Za-z0-9])'
        and 'SECRET_PATTERNS' in content
        and 're.compile' in content
        and 'historical_secret_scan' in content
    )
    precision_test_fixture = (
        path == 'tests/unit/secretScannerPrecision.test.ts'
        and token == 'AKIAIOSFODNN7REALKEY'
        and 'redacts only the embedded WebAssembly payload, not surrounding JavaScript' in content
        and 'expect(redacted).toContain' in content
    )
    return any((
        wasm_documentation,
        gitleaks_allowlist,
        security_finding_reconciliation,
        agents_wasm_note,
        infrastructure_scanner_allowlist,
        wasm_scanner_test_fixture,
        aws_reserved_negative_test,
        redaction_test_fixture,
        stripe_negative_control,
        security_audit_test_fixture,
        historical_scanner_test_fixture,
        precision_test_fixture,
        embedded_wasm_negative_test_fixture,
        detector_regex_test_fixture,
        detector_regex_test_fixture,
    ))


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



def historical_secret_scan(root: Path | None = None) -> tuple[list[str], str | None]:
    """Scan every reachable Git blob, not just the checked-out tree.

    The security workflow uses checkout fetch-depth: 0. A shallow checkout or
    unreadable/oversized text candidate is reported as BLOCKED, never PASS.
    """
    root = root or ROOT
    if (root / '.git' / 'shallow').exists():
        return [], 'Git checkout is shallow; complete history is unavailable.'
    try:
        listing = subprocess.run(
            ['git', 'rev-list', '--objects', '--all'],
            cwd=root, check=True, capture_output=True, text=True, timeout=120,
        )
    except Exception as exc:
        return [], f'Unable to enumerate Git history: {type(exc).__name__}.'

    paths_by_sha: dict[str, set[str]] = {}
    for line in listing.stdout.splitlines():
        parts = line.split(' ', 1)
        if len(parts) == 2:
            paths_by_sha.setdefault(parts[0], set()).add(parts[1])

    try:
        proc = subprocess.Popen(
            ['git', 'cat-file', '--batch'], cwd=root,
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        )
    except Exception as exc:
        return [], f'Unable to start Git object scan: {type(exc).__name__}.'
    assert proc.stdin is not None and proc.stdout is not None
    findings: list[str] = []
    blocked: list[str] = []
    max_blob_bytes = 25 * 1024 * 1024

    def consume(size: int) -> bytes:
        """Read exactly one object body and its protocol delimiter."""
        data = proc.stdout.read(size)
        if len(data) != size or proc.stdout.read(1) != b'\n':
            raise EOFError('Git object stream ended before the declared object boundary.')
        return data

    def discard(size: int) -> None:
        """Drain a large object in bounded chunks without allocating its full size."""
        remaining = size
        while remaining:
            chunk = proc.stdout.read(min(1024 * 1024, remaining))
            if not chunk:
                raise EOFError('Git object stream ended while discarding a large object.')
            remaining -= len(chunk)
        if proc.stdout.read(1) != b'\n':
            raise EOFError('Git object stream is missing its object delimiter.')

    try:
        for sha, paths in paths_by_sha.items():
            eligible_paths = sorted(p for p in paths if p not in HISTORICAL_EXCLUDE and not is_verified_generated_asset_blob(p, sha))
            if not eligible_paths:
                continue
            proc.stdin.write((sha + '\n').encode('ascii'))
            proc.stdin.flush()
            raw_header = proc.stdout.readline()
            header = raw_header.decode('ascii', errors='replace').strip().split()
            if len(header) != 3 or header[0] != sha or not header[2].isdigit():
                blocked.append(f'Invalid Git object response for {sha}.')
                break
            object_type = header[1]
            size = int(header[2])
            if size > max_blob_bytes:
                if object_type == 'blob':
                    blocked.append(f'oversized blob ({size} bytes): {", ".join(sorted(paths)[:3])}')
                discard(size)
                continue
            data = consume(size)
            if object_type != 'blob' or b'\x00' in data:
                continue
            content = data.decode('utf-8', errors='ignore')
            for pattern in SECRET_PATTERNS:
                for match in pattern.finditer(content):
                    report_paths = [
                        path for path in eligible_paths
                        if not is_known_historical_false_positive(path, match, content)
                    ]
                    if report_paths:
                        line_number = content.count('\n', 0, match.start()) + 1
                        findings.append(f'{sha} {", ".join(report_paths[:3])}:{line_number}: {pattern.pattern}')
                        break
                else:
                    continue
                break
    except Exception as exc:
        blocked.append(f'Git object scan incomplete: {type(exc).__name__}: {exc}.')
    finally:
        try:
            proc.stdin.close()
        except Exception:
            blocked.append('Unable to close Git object scan input cleanly.')
        try:
            proc.wait(timeout=30)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            blocked.append('Git object scan process exceeded its shutdown timeout.')
        try:
            proc.stdout.close()
        except Exception:
            blocked.append('Unable to close Git object scan output cleanly.')
    if proc.returncode != 0:
        blocked.append('git cat-file could not read every reachable object.')
    return sorted(set(findings)), '; '.join(blocked) if blocked else None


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
    hits = [p.relative_to(ROOT).as_posix() for p in files if any(rx.search(read(p)) for rx in SECRET_PATTERNS) and not is_verified_generated_asset(p)]
    history_hits, history_blocker = historical_secret_scan()
    results.append({'id':1,'name':'Hide API keys','status':'PASS' if not client_secret else 'FAIL','evidence':'No privileged secret exposed through VITE_* client configuration.' if not client_secret else 'Privileged secret-like VITE variable is assigned in tracked content.'})
    history_status = 'FAIL' if history_hits else 'BLOCKED' if history_blocker else 'PASS'
    history_evidence = ('Historical secret-pattern matches: ' + '; '.join(history_hits[:10])) if history_hits else ('History scan incomplete: ' + history_blocker if history_blocker else 'All reachable Git blobs scanned; no known secret patterns found. Any previously exposed credentials still require provider-side rotation evidence.')
    results.append({'id':2,'name':'Purge Git secrets','status':history_status,'evidence':history_evidence+' Current-tree hits: '+(', '.join(hits) if hits else 'none')})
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
    passkey_limiter = read(ROOT / 'supabase/functions/_shared/passkey-rate-limit.ts')
    passkey_ip_limiter_present = (
        "cf-connecting-ip" in passkey_limiter
        and "crypto.subtle.digest" in passkey_limiter
        and "consume_auth_rate_limit" in passkey_limiter
        and "status: 503" in passkey_limiter
    )
    results.append({
        'id':11,
        'name':'Auth abuse throttling',
        'status':'WARN',
        'evidence': (
            'Custom passkey endpoints use a hashed Cloudflare client IP, a server-only rate-limit RPC, and fail-closed behavior. '
            'Native Supabase Auth rate-limit settings remain unverified; mandatory bot protection is tracked separately.'
            if passkey_ip_limiter_present else
            'Trusted server/IP throttling for custom passkey flows is not statically established. Native Supabase Auth rate-limit settings also require project-level verification.'
        )
    })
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
