#!/usr/bin/env python3
"""Enforce the Avenize session-lifecycle contract (P0 security).

Two defects motivated this guard, both of which shipped and looked fine:

  1. "Sign out all devices" rendered as a button with no click handler. It
     looked actionable and did nothing, so a user who suspected account
     compromise could not actually end other sessions.

  2. The only sign-out path used `scope: 'local'`. Supabase's signOut default
     is `'global'`, so the distinction is invisible at the call site: omitting
     the scope would silently end sessions on the user's other devices, and
     writing 'local' means the all-devices control needs a separate, explicit
     path. Both scopes must therefore be explicit and distinct.

  3. The security Activity Log read `audit_logs`, whose RLS is owner/admin
     only, and which never receives authentication events. An ordinary employee
     — the person most likely to ask "was my account accessed?" — saw a
     permanent empty state. The panel must read the caller-scoped source.

Exit code: 0 = contract holds, 1 = violation.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

AUTH_CONTEXT = ROOT / "src" / "lib" / "AuthContext.tsx"
SECURITY_SETTINGS = ROOT / "src" / "pages" / "SecuritySettings.tsx"
SECURITY_EVENTS = ROOT / "src" / "lib" / "securityEvents.ts"
MIGRATION = ROOT / "supabase" / "migrations" / "zzzc_my_security_events.sql"

violations = []


def _mask_js_non_code(source):
    """Blank comments and string/template literals while preserving line breaks."""
    masked = list(source)
    index = 0
    quote = None
    escaped = False
    line_comment = False
    block_comment = False

    while index < len(source):
        char = source[index]
        nxt = source[index + 1] if index + 1 < len(source) else ""

        if line_comment:
            if char == "\n":
                line_comment = False
            else:
                masked[index] = " "
        elif block_comment:
            if char == "*" and nxt == "/":
                masked[index] = masked[index + 1] = " "
                block_comment = False
                index += 1
            elif char != "\n":
                masked[index] = " "
        elif quote:
            if char != "\n":
                masked[index] = " "
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
        elif char == "/" and nxt == "/":
            masked[index] = masked[index + 1] = " "
            line_comment = True
            index += 1
        elif char == "/" and nxt == "*":
            masked[index] = masked[index + 1] = " "
            block_comment = True
            index += 1
        elif char in ("'", '"', chr(96)):
            masked[index] = " "
            quote = char
        index += 1

    return "".join(masked)


def find_unscoped_sign_outs(source):
    """Return line numbers for code calls lacking an explicit scope option."""
    code = _mask_js_non_code(source)
    call_pattern = re.compile(r"\.signOut\s*(?:\?\.)?\s*\(")
    unscoped = []

    for match in call_pattern.finditer(code):
        depth = 1
        index = match.end()
        while index < len(code) and depth:
            if code[index] == "(":
                depth += 1
            elif code[index] == ")":
                depth -= 1
            index += 1

        arguments = code[match.end():index - 1] if depth == 0 else ""
        has_scope = (
            depth == 0
            and bool(re.search(r"(?:^|[,{])\s*scope\s*:", arguments))
        )
        if not has_scope:
            unscoped.append(source[:match.start()].count("\n") + 1)

    return unscoped

def has_pinned_security_definer_search_path(migration):
    """SECURITY DEFINER must not inherit a caller-controlled search_path."""
    return bool(re.search(r"(?i)\\bset\\s+search_path\\s*=\\s*''", migration))


def read(path):
    if not path.exists():
        violations.append(f"missing required file: {path.relative_to(ROOT)}")
        return ""
    return path.read_text(encoding="utf-8")


def main():
    auth = read(AUTH_CONTEXT)
    settings = read(SECURITY_SETTINGS)
    events = read(SECURITY_EVENTS)
    migration = read(MIGRATION)

    # --- 1. Both sign-out scopes are explicit and distinct -----------------
    if not re.search(r"signOut\(\{\s*scope:\s*'local'\s*\}\)", auth):
        violations.append(
            "AuthContext signOut() must pass an explicit { scope: 'local' } — an "
            "omitted scope defaults to 'global' and would end other devices' sessions"
        )
    if not re.search(r"signOut\(\{\s*scope:\s*'global'\s*\}\)", auth):
        violations.append(
            "AuthContext signOutAllDevices() must pass an explicit { scope: 'global' }"
        )
    if not re.search(r"signOutAllDevices:\s*\(\)\s*=>\s*Promise<boolean>", auth):
        violations.append(
            "AuthContext must expose signOutAllDevices(): Promise<boolean> so the "
            "caller can report a failed revocation instead of claiming success"
        )

    # --- 2. The all-devices control is wired, confirmed and honest ---------
    if "onClick={handleSignOutAllDevices}" not in settings:
        violations.append(
            "SecuritySettings 'Sign out all devices' has no click handler (dead control)"
        )
    if not re.search(r"handleSignOutAllDevices[\s\S]{0,400}?window\.confirm", settings):
        violations.append(
            "Sign out all devices is account-wide and destructive; it must confirm first"
        )
    if "signOutAllState === 'failed'" not in settings:
        violations.append(
            "Sign out all devices must surface a failed revocation — Supabase cannot "
            "revoke an already-issued access token, so success cannot be assumed"
        )

    # --- 3. The security activity log reads the caller-scoped source -------
    if "fetchMySecurityEvents(" not in settings:
        violations.append(
            "SecuritySettings Activity Log must load the caller-scoped security events"
        )
    if "securityEvents.map(" not in settings:
        violations.append("SecuritySettings must render the security events list")

    # --- 4. The RPC is caller-scoped and not client-readable directly ------
    if "security definer" not in migration.lower():
        violations.append(
            "my_security_events must be SECURITY DEFINER: security_audit_log is "
            "revoked from anon/authenticated, so it is the only correct access path"
        )
    if not has_pinned_security_definer_search_path(migration):
        violations.append(
            "my_security_events must pin search_path to the empty path; all referenced objects are schema-qualified"
        )
    if "e.user_id = (select auth.uid())" not in migration:
        violations.append(
            "my_security_events must scope to the caller's own user_id — a "
            "cross-user read of security events is a new authorization decision"
        )
    if re.search(r"p_user_id", migration):
        violations.append(
            "my_security_events must not accept a user id parameter"
        )
    if "from public, anon" not in migration or "to authenticated" not in migration:
        violations.append(
            "my_security_events must be revoked from public/anon and granted to authenticated"
        )

    # --- 5. The client module owns the vocabulary --------------------------
    if "securityEventLabel" not in events or "securityEventTone" not in events:
        violations.append(
            "securityEvents.ts must own the event label/tone contract so the page "
            "carries no raw event-type branching"
        )

    # --- 6. No sign-out anywhere is left on the implicit default ----------
    # supabase-js declares `async signOut(options = { scope: 'global' })`. An
    # omitted scope therefore revokes EVERY session on EVERY device, while
    # reading at the call site like an ordinary local sign-out. Found in
    # Login.tsx: cancelling the MFA challenge signed the user out of their phone
    # and other browsers too. Every call must state its scope.
    unscoped = []
    for path in sorted((ROOT / "src").rglob("*.ts*")):
        source = path.read_text(encoding="utf-8")
        for line in find_unscoped_sign_outs(source):
            unscoped.append(f"{path.relative_to(ROOT)}:{line}")
    if unscoped:
        violations.append(
            "signOut() called without an explicit scope (defaults to 'global', "
            "signing the user out of every device): " + ", ".join(unscoped)
        )

    local_scope = "local" if re.search(r"scope: 'local'", auth) else "MISSING"
    global_scope = "global" if re.search(r"scope: 'global'", auth) else "MISSING"
    control = "wired" if "onClick={handleSignOutAllDevices}" in settings else "DEAD"
    log_source = "caller-scoped" if "fetchMySecurityEvents(" in settings else "MISSING"

    print("Avenize session-lifecycle contract")
    print("-" * 34)
    print(f"signOut scope          : {local_scope}")
    print(f"signOutAllDevices scope: {global_scope}")
    print(f"all-devices control    : {control}")
    print(f"activity-log source    : {log_source}")

    if violations:
        print("\nVIOLATIONS:")
        for v in violations:
            print(f"  - {v}")
        print("\nRESULT: SESSION LIFECYCLE CONTRACT BROKEN")
        sys.exit(1)

    print("\nRESULT: SESSION LIFECYCLE CONTRACT HOLDS")
    sys.exit(0)


if __name__ == "__main__":
    main()
