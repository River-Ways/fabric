#!/usr/bin/env python3
"""Static SECURITY DEFINER triage inventory.

This is deliberately NOT an effective PostgreSQL privilege calculator and does
not prove caller/tenant authorization. It scans migration text for review leads.
Catalog verification is required before access-control remediation.
"""
import glob
import re

OPTION_TAIL_LIMIT = 600
PUBLIC_BY_DESIGN = {
    'accept_portal_invitation', 'convert_currency', 'decline_signature',
    'get_enabled_sso_providers', 'get_exchange_rate', 'get_pricing_tiers',
    'get_public_country_options', 'get_public_regional_pricing',
    'get_quote_by_token', 'mark_signature_viewed', 'respond_to_quote',
    'verify_portal_session',
}
GUARD_PATTERNS = [
    r'get_current_staff', r'auth\.uid\(\)', r'is_platform_admin',
    r'FROM\s+(public\.)?staff', r'auth\.jwt\(\)',
    r'user_id\s*=\s*auth\.uid\(\)',
]

def split_functions(sql):
    """Extract candidate function bodies; SQL parsing is intentionally approximate."""
    funcs = []
    pattern = (r'CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+'
               r'(?:public\.)?([a-zA-Z_][\w]*)\s*\(([^)]*)\)')
    for match in re.finditer(pattern, sql, re.IGNORECASE):
        name, params = match.group(1), match.group(2)
        rest = sql[match.end():]
        as_match = re.search(r'\bAS\s+(\$[\w$]*\$)', rest, re.IGNORECASE)
        if not as_match:
            continue
        tag = as_match.group(1)
        body_start = sql.find(tag, match.end()) + len(tag)
        body_end = sql.find(tag, body_start)
        if body_end < 0:
            continue
        body = sql[body_start:body_end]
        # PostgreSQL normally declares SECURITY DEFINER and SET search_path
        # before AS, although some valid definitions place options afterward.
        # Include both sides of the dollar-quoted body so the inventory does
        # not silently miss the common declaration form.
        declaration = sql[match.end():body_start]
        post_body = sql[body_end + len(tag):body_end + len(tag) + OPTION_TAIL_LIMIT]
        tail = (declaration + " " + post_body).split(';')[0]
        funcs.append({'name': name, 'params': params, 'body': body, 'tail': tail})
    return funcs

def classify(function):
    secdef = bool(re.search(r'SECURITY\s+DEFINER', function['tail'], re.IGNORECASE))
    identity_signal = any(re.search(pattern, function['body'], re.IGNORECASE)
                          for pattern in GUARD_PATTERNS)
    has_business_id = bool(re.search(r'business_id\b', function['params'], re.IGNORECASE))
    has_search_path = bool(re.search(r'\bsearch_path\b', function['tail'], re.IGNORECASE))
    public_allowlisted = function['name'] in PUBLIC_BY_DESIGN
    flags = []
    if secdef and not identity_signal and not public_allowlisted:
        flags.append('NO_IDENTITY_SIGNAL_CANDIDATE')
    if secdef and has_business_id and not identity_signal and not public_allowlisted:
        flags.append('BUSINESS_ID_NO_SIGNAL_CANDIDATE')
    if secdef and not has_search_path:
        flags.append('NO_SEARCH_PATH_TEXT_CANDIDATE')
    return {'secdef': secdef, 'identity_signal': identity_signal,
            'has_business_id': has_business_id, 'has_search_path': has_search_path,
            'public_allowlisted': public_allowlisted, 'flags': flags}

def collect_explicit_privilege_events(filelist):
    """Keep ordered statements with exact textual signatures; do not infer effective grants."""
    pattern = re.compile(
        r'\b(GRANT|REVOKE)\s+(EXECUTE|ALL(?:\s+PRIVILEGES)?)\s+'
        r'ON\s+FUNCTION\s+((?:[a-zA-Z_][\w]*\.)?[a-zA-Z_][\w]*\s*\([^;]*?\))\s+'
        r'(?:TO|FROM)\s+([^;]+);',
        re.IGNORECASE | re.DOTALL,
    )
    events = []
    for path in filelist:
        with open(path, encoding='utf-8', errors='replace') as source:
            sql = source.read()
        for match in pattern.finditer(sql):
            events.append({
                'migration': path.rsplit('/', 1)[-1],
                'operation': match.group(1).upper(),
                'privilege': re.sub(r'\s+', ' ', match.group(2)).upper(),
                'signature': re.sub(r'\s+', ' ', match.group(3)).strip(),
                'roles': re.sub(r'\s+', ' ', match.group(4)).strip(),
            })
    return events

def collect_unmodeled_acl_statements(filelist):
    """Surface privilege/lifecycle syntax this text inventory does not model."""
    patterns = [
        re.compile(r'\bALTER\s+DEFAULT\s+PRIVILEGES\b[^;]*;', re.IGNORECASE | re.DOTALL),
        re.compile(r'\b(?:GRANT|REVOKE)\b[^;]*\bON\s+ALL\s+FUNCTIONS\b[^;]*;', re.IGNORECASE | re.DOTALL),
        re.compile(r'\bALTER\s+FUNCTION\b[^;]*;', re.IGNORECASE | re.DOTALL),
        re.compile(r'\bDROP\s+FUNCTION\b[^;]*;', re.IGNORECASE | re.DOTALL),
    ]
    findings = []
    for path in filelist:
        with open(path, encoding='utf-8', errors='replace') as source:
            sql = source.read()
        for pattern in patterns:
            for match in pattern.finditer(sql):
                findings.append({
                    'migration': path.rsplit('/', 1)[-1],
                    'statement': re.sub(r'\s+', ' ', match.group(0)).strip(),
                })
    return findings

def main():
    latest = {}
    filelist = sorted(glob.glob('supabase/migrations/*.sql'))
    for path in filelist:
        with open(path, encoding='utf-8', errors='replace') as source:
            sql = source.read()
        for function in split_functions(sql):
            # Textual argument declarations are not canonical PostgreSQL signatures.
            key = (function['name'], re.sub(r'\s+', ' ', function['params']).strip())
            function['migration'] = path.rsplit('/', 1)[-1]
            latest[key] = function

    functions = list(latest.values())
    for function in functions:
        function.update(classify(function))
    secdef = [function for function in functions if function['secdef']]
    flagged = [function for function in functions if function['flags']]
    business_id_candidates = [function for function in functions
                              if 'BUSINESS_ID_NO_SIGNAL_CANDIDATE' in function['flags']]
    events = collect_explicit_privilege_events(filelist)
    unmodeled_acl = collect_unmodeled_acl_statements(filelist)

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines += [
        '- Functions scanned (latest textual declaration key): **{}**'.format(len(functions)),
        '- SECURITY DEFINER candidates: **{}**'.format(len(secdef)),
        '- Manually allowlisted public names (not safety-verified): **{}**'.format(
            len(PUBLIC_BY_DESIGN & {function['name'] for function in functions})),
        '- Heuristic candidates (not confirmed vulnerabilities): **{}**'.format(len(flagged)),
        '- Business-ID/no-identity-signal candidates: **{}**'.format(len(business_id_candidates)),
        '- Unmodeled privilege/function-lifecycle statements surfaced for manual review: **{}**'.format(len(unmodeled_acl)),
        '',
        '> This parser is approximate. Argument declarations are not canonical PostgreSQL identity arguments. '
        'A text match is not proof of authorization; absence of a match is not proof of vulnerability. '
        'Effective privileges require catalog inspection including default privileges, role membership, '
        'ownership, schema privileges and grants inherited through roles.',
        '',
        '| Function | Declared arguments (truncated) | DEFINER | Identity signal | business_id arg | search_path text | Effective EXECUTE privilege | Triage flags |',
        '|---|---|---|---|---|---|---|---|',
    ]
    for function in sorted(functions, key=lambda item: (item['name'], item['params'])):
        lines.append(
            "| `{}` | {} | {} | {} | {} | {} | NOT CALCULATED | {} |".format(
                function['name'], function['params'].strip().replace('|', '\\|')[:60],
                'YES' if function['secdef'] else '',
                'signal only' if function['identity_signal'] else 'none detected',
                'yes' if function['has_business_id'] else '',
                'present' if function['has_search_path'] else 'not detected',
                ', '.join(function['flags']),
            )
        )
    lines += [
        '', '## Explicit migration privilege statements (ordered text evidence)', '',
        'Exact textual signatures are retained below. These events are NOT joined to function rows and '
        'are NOT an effective privilege calculation. Statements hidden in dynamic SQL or non-migration '
        'operations may be missed.',
        '', '| Migration | Operation | Privilege | Exact textual signature | Roles |',
        '|---|---|---|---|---|',
    ]
    for event in events:
        lines.append("| `{}` | {} | {} | `{}` | {} |".format(
            event['migration'], event['operation'], event['privilege'],
            event['signature'].replace('|', '\\|'), event['roles'].replace('|', '\\|')))
    lines += ['', '## Unmodeled privilege and function-lifecycle statements', '',
              'These constructs are surfaced but NOT interpreted. Review them manually; their presence means this inventory is incomplete for the affected migration.',
              '', '| Migration | Statement (truncated) |', '|---|---|']
    for finding in unmodeled_acl:
        lines.append('| `{}` | `{}` |'.format(finding['migration'], finding['statement'].replace('|', '\\\\|')[:240]))
    with open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w', encoding='utf-8') as output:
        output.write('\n'.join(lines) + '\n')

    matrix = [
        '# RPC Attack Matrix (generated — scripts/security_inventory.py)', '',
        'Every sensitive RPC requires anonymous, wrong-tenant, wrong-role, removed-member, '
        'sibling-business, null-input, duplicate-call, replay and extreme-input tests where applicable. '
        'Priority labels below are triage ordering only, not vulnerability severity.',
        '',
        '| RPC | business_id arg | identity signal (heuristic) | effective EXECUTE privilege | triage class | triage priority |',
        '|---|---|---|---|---|---|',
    ]
    for function in sorted(secdef, key=lambda item: (item['identity_signal'], item['name'])):
        if function['public_allowlisted']:
            triage_class, priority = 'MANUAL_PUBLIC_ALLOWLIST_REVIEW', 'review contract'
        elif not function['identity_signal'] and function['has_business_id']:
            triage_class, priority = 'BUSINESS_ID_NO_SIGNAL_CANDIDATE', 'investigate first'
        elif not function['identity_signal']:
            triage_class, priority = 'NO_IDENTITY_SIGNAL_CANDIDATE', 'investigate'
        else:
            triage_class, priority = 'IDENTITY_SIGNAL_ONLY', 'verify actual checks'
        matrix.append("| `{}` | {} | {} | NOT CALCULATED | {} | {} |".format(
            function['name'], 'yes' if function['has_business_id'] else '',
            'present; not proof' if function['identity_signal'] else 'none detected',
            triage_class, priority))
    with open('supabase/security/RPC_ATTACK_MATRIX.md', 'w', encoding='utf-8') as output:
        output.write('\n'.join(matrix) + '\n')

    print('scanned={} secdef={} triage_candidates={} business_id_candidates={} explicit_privilege_events={} unmodeled_acl_statements={}'.format(
        len(functions), len(secdef), len(flagged), len(business_id_candidates), len(events), len(unmodeled_acl)))

if __name__ == '__main__':
    main()
