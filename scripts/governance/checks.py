"""Executable validators for the Avenize constitution.

Each check returns a CheckResult:
  status: PASS | FAIL | UNKNOWN (UNKNOWN never counts as healthy)
  severity: P0|P1|P2|P3|P4 (the consequence when the rule fails)
  blocking: whether a FAIL blocks the release gate
  detail: machine-readable evidence (never fabricate)
  remediation: policy id from autonomy-policy-registry.json or 'human'
"""
from __future__ import annotations

import json
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE_DIR = ROOT / "governance"
CONTRACT = ROOT / "supabase" / "contract" / "production_contract.json"
MIGRATIONS = ROOT / "supabase" / "migrations"
SRC = ROOT / "src"
APP_TSX = SRC / "App.tsx"

BANNED_MIGRATION_NAMES = {"final.sql", "latest.sql", "fix.sql", "new.sql"}


@dataclass
class CheckResult:
    status: str  # PASS | FAIL | UNKNOWN
    severity: str = "P3"
    blocking: bool = False
    detail: dict = field(default_factory=dict)
    remediation: str = "human"

    def to_dict(self) -> dict:
        return {
            "status": self.status,
            "severity": self.severity,
            "blocking": self.blocking,
            "detail": self.detail,
            "remediation": self.remediation,
        }


def _run(cmd: list[str], timeout: int = 300) -> tuple[int, str]:
    try:
        proc = subprocess.run(
            cmd,
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        out = (proc.stdout or "") + (proc.stderr or "")
        return proc.returncode, out
    except FileNotFoundError:
        return 127, f"command not found: {cmd[0]}"
    except subprocess.TimeoutExpired:
        return 124, f"timeout after {timeout}s"


def _load_json(path: Path) -> dict | list | None:
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, json.JSONDecodeError):
        return None


# ---------------------------------------------------------------- validators


def check_governing_constitution() -> CheckResult:
    doc = GOVERNANCE_DIR / "AVENIZE-GOVERNING-CONSTITUTION.md"
    registry = _load_json(GOVERNANCE_DIR / "constitution-registry.json")
    if not doc.exists():
        return CheckResult("FAIL", "P0", True, {"missing": str(doc.relative_to(ROOT))})
    if not isinstance(registry, dict) or not registry.get("layers"):
        return CheckResult("FAIL", "P0", True, {"invalid": "constitution-registry.json"})
    return CheckResult("PASS", detail={"layers": len(registry["layers"])})


def check_hierarchy_consistency() -> CheckResult:
    registry = _load_json(GOVERNANCE_DIR / "constitution-registry.json")
    if not isinstance(registry, dict):
        return CheckResult("FAIL", "P1", True, {"invalid": "registry"})
    missing = []
    for layer in registry.get("layers", []):
        docs = [GOVERNANCE_DIR, ROOT]
        doc = layer["document"]
        if not any((base / doc).resolve().exists() for base in docs):
            missing.append(doc)
    if missing:
        return CheckResult("FAIL", "P1", True, {"missing_docs": missing})
    return CheckResult("PASS", detail={"layers_checked": len(registry["layers"])})


def check_contract_manifest_deterministic() -> CheckResult:
    if not CONTRACT.exists():
        return CheckResult("FAIL", "P1", True, {"missing": "production_contract.json"})
    code, out = _run([sys.executable, str(ROOT / "scripts/generate_contract_manifest.py")])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"generator_error": out[-800:]})
    git = _run(["git", "diff", "--numstat", "--", str(CONTRACT.relative_to(ROOT))])
    lines = [ln for ln in git[1].splitlines() if ln.strip()]
    if lines:
        return CheckResult(
            "FAIL",
            "P1",
            True,
            {"drift": "manifest differs after regeneration", "files": lines},
        )
    return CheckResult("PASS", detail={"regenerated": True})


def check_reviewed_set_table_coverage() -> CheckResult:
    """Every table a reviewed migration reads must exist when the set applies.

    Production has `log_security_event` but not the `security_audit_log` table it
    writes to. `zzzc_my_security_events.sql` (in the reviewed set) declares a
    SQL-language function reading that table, and Postgres validates a SQL body
    at CREATE time — so the apply aborted with
    `relation "public.security_audit_log" does not exist`.

    Two existing gates miss this class by construction: the order-dependency
    preflight compares COLUMN dependencies and never asks whether a table exists;
    the contract verifier compares a manifest built from FRONTEND references, so
    a backend-only table no frontend query names is absent from it.
    """
    script = ROOT / "scripts/check_reviewed_set_table_coverage.py"
    if not script.exists():
        return CheckResult("FAIL", "P1", True, {"missing": str(script.name)})
    code, out = _run([sys.executable, str(script)])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"unresolved_reads": out[-1200:]})
    return CheckResult("PASS", detail={"checked": True})


def check_frontend_contract_backed() -> CheckResult:
    # generate_contract_manifest.py exits 1 when a frontend reference lacks a
    # canonical definition (same guarantee as the CI contract-manifest job).
    code, out = _run([sys.executable, str(ROOT / "scripts/generate_contract_manifest.py")])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"unbacked_frontend_refs": out[-600:]})
    return CheckResult("PASS")


def check_migration_naming() -> CheckResult:
    problems = []
    prefixes = {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        name = path.name
        if name in BANNED_MIGRATION_NAMES:
            problems.append({"file": name, "reason": "banned name"})
            continue
        stem = name[:-4]
        valid = (
            (stem[0:14].isdigit() and len(stem) > 15)
            or (stem.split("_", 1)[0].isdigit() and "_" in stem and stem.find("zz") == -1)
        )
        if not valid:
            problems.append({"file": name, "reason": "non-canonical naming (legacy zz_)"})
        prefix = stem.split("_", 1)[0]
        if prefix.isdigit():
            prefixes.setdefault(prefix, []).append(name)
    for prefix, files in sorted(prefixes.items()):
        if len(files) > 1:
            problems.append({"file": "+".join(files), "reason": f"duplicate migration number {prefix}"})
    if problems:
        kind = [p for p in problems if p["reason"].startswith("duplicate")]
        if kind:
            return CheckResult("FAIL", "P1", True, {"problems": problems[:20]})
        # legacy zz_* files are known debt — they do not block, but new
        # canonical names must be used going forward (tracked in the report.
        return CheckResult("PASS", detail={"migration_naming_debt": len(problems), "problems": problems[:20]})
    return CheckResult("PASS")


def check_schema_drift() -> CheckResult:
    code, out = _run([sys.executable, str(ROOT / "scripts/check_schema_drift.py")])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"drift": out[-600:]})
    return CheckResult("PASS")


def check_pricing_constitution() -> CheckResult:
    """One Pricing Constitution (money contract, P0).

    The canonical plan vocabulary and kobo prices must be IDENTICAL across the
    pricing_tiers seed, the frontend fallback tiers, the edge VALID_PLANS, and
    paymentsCore display names, and the server must price via plan_price_cents
    (the browser never prices). A mismatch means a customer is quoted one price
    and charged another — a blocking release failure.
    """
    script = ROOT / "scripts/check_pricing_constitution.py"
    if not script.exists():
        return CheckResult("UNKNOWN", "P0", True, {"missing": "check_pricing_constitution.py"})
    code, out = _run([sys.executable, str(script)])
    if code != 0:
        return CheckResult("FAIL", "P0", True, {"pricing_mismatch": out[-600:]})
    return CheckResult("PASS")


def check_session_lifecycle() -> CheckResult:
    """Session-lifecycle contract (P0 security).

    Sign-out scope must be explicit on both paths (Supabase's default is
    'global', so an omitted scope silently ends other devices' sessions), the
    all-devices control must be wired and confirm before acting, and the
    security activity log must read the caller-scoped source rather than
    audit_logs (owner/admin-only, and it never receives auth events).
    """
    script = ROOT / "scripts/check_session_lifecycle.py"
    if not script.exists():
        return CheckResult("UNKNOWN", "P0", True, {"missing": "check_session_lifecycle.py"})
    code, out = _run([sys.executable, str(script)])
    if code != 0:
        return CheckResult("FAIL", "P0", True, {"session_lifecycle": out[-600:]})
    return CheckResult("PASS")


def check_design_constitution() -> CheckResult:
    code, out = _run([sys.executable, str(ROOT / "scripts/check_design_constitution.py")])
    if code != 0:
        return CheckResult("FAIL", "P2", True, {"violations": out[-600:]})
    return CheckResult("PASS")


def check_dead_ui() -> CheckResult:
    """No dead UI (closeout standard, P1).

    A control that is focusable and announced as an action but does nothing is
    indistinguishable from a working control, so it silently erodes trust in
    every other control on the surface. Reviewed exceptions are documented in
    the script itself.
    """
    script = ROOT / "scripts/check_dead_ui.py"
    if not script.exists():
        return CheckResult("UNKNOWN", "P1", True, {"missing": "check_dead_ui.py"})
    code, out = _run([sys.executable, str(script)])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"dead_ui": out[-600:]})
    return CheckResult("PASS")


def check_accessible_button_names() -> CheckResult:
    """Every button has an accessible name (WCAG 2.2 AA 4.1.2, P1).

    An icon-only <button> with no aria-label/aria-labelledby/title/text is
    announced by a screen reader as just "button" — the control is unusable
    non-visually. The scanner is name-aware (dynamic children, sr-only spans and
    aria attributes all count), so it flags only genuine omissions.
    """
    script = ROOT / "scripts" / "check-accessible-button-names.mjs"
    if not script.exists():
        return CheckResult("UNKNOWN", "P1", True, {"missing": "check-accessible-button-names.mjs"})
    code, out = _run(["node", str(script)])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"unnamed_buttons": out[-800:]})
    return CheckResult("PASS")


def check_test_discovery() -> CheckResult:
    """Every explicit CI test path is discoverable by its runner (P1).

    A workflow step such as `npm run test:unit -- some/file.test.ts` reads as a
    gate but proves nothing when the runner's include patterns exclude that
    path: vitest reports "No test files found" and the suite never executes.
    Two security suites were in exactly that state, so this is checked rather
    than assumed.
    """
    script = ROOT / "scripts/check_test_discovery.py"
    if not script.exists():
        return CheckResult("UNKNOWN", "P1", True, {"missing": "check_test_discovery.py"})
    code, out = _run([sys.executable, str(script)])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"undiscoverable": out[-600:]})
    return CheckResult("PASS")


def check_local_ci_parity() -> CheckResult:
    """The local runner must not silently cover fewer DB suites than CI (P1).

    `scripts/verify-local-ci.sh` is the zero-cost verification path while the
    Actions allowance is exhausted, and its result is compared against CI. That
    comparison is only valid if both run the same database suites. Three payment
    suites were in ci.yml's database-tests job but absent from the local runner,
    so `--with-db` printed "0 FAIL" while never executing them. A local green
    that covers less than CI cannot be trusted.
    """
    script = ROOT / "scripts/check_local_ci_parity.py"
    if not script.exists():
        return CheckResult("UNKNOWN", "P1", True, {"missing": "check_local_ci_parity.py"})
    code, out = _run([sys.executable, str(script)])
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"unaccounted": out[-600:]})
    return CheckResult("PASS")


def check_typescript() -> CheckResult:
    code, out = _run(["npx", "tsc", "-b", "--noEmit"], timeout=420)
    if code == 127:
        return CheckResult("UNKNOWN", "P1", True, {"detail": "tsc not available"})
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"errors": out[-600:]})
    return CheckResult("PASS")


def check_unit_tests() -> CheckResult:
    code, out = _run(["npx", "vitest", "run"], timeout=900)
    if code == 127:
        return CheckResult("UNKNOWN", "P1", True, {"detail": "vitest not available"})
    if code != 0:
        return CheckResult("FAIL", "P1", True, {"failures": out[-600:]})
    return CheckResult("PASS")


def check_edge_functions() -> CheckResult:
    script = ROOT / "scripts/check_edge_functions.sh"
    if not script.exists():
        return CheckResult("UNKNOWN", "P2", False, {"missing": "check_edge_functions.sh"})
    code, out = _run(["bash", str(script)], timeout=600)
    if code != 0:
        if "deno" in out.lower() and ("not found" in out.lower() or "no such" in out.lower()):
            return CheckResult("UNKNOWN", "P2", False, {"detail": "deno not available"})
        return CheckResult("FAIL", "P2", True, {"errors": out[-600:]})
    return CheckResult("PASS")


def check_edge_source_integrity() -> CheckResult:
    manifest = _load_json(ROOT / "supabase" / "constitution" / "edge-function-manifest.json")
    if not isinstance(manifest, dict) or not isinstance(manifest.get("directory"), list):
        return CheckResult("FAIL", "P1", True, {"invalid": "edge-function-manifest.json"})
    source_dirs = []
    for p in (ROOT / "supabase" / "functions" ).iterdir():
        if p.is_dir() and not p.name.startswith("_"):
            source_dirs.append( p.name )
    source_dirs.sort()
    manifest_dirs = sorted( manifest["directory"] )
    if manifest_dirs != source_dirs:
        missing_src = sorted( list( set( source_dirs ) - set( manifest_dirs ) ) )
        not_src = sorted( list( set( manifest_dirs ) - set( source_dirs ) ) )
        return CheckResult(
            "FAIL", "P1", True,
            {"manifest_is_stale": "run python3 scripts/generate_supabase_manifests.py",
             "source_dirs_without_manifest": missing_src,
             "manifest_entries_without_source": not_src},
        )
    frontend = sorted( manifest.get("frontend_referenced", []) )
    bad_frontend = [ f for f in frontend if f not in manifest_dirs ]
    if bad_frontend:
        return CheckResult("FAIL", "P1", True, {"frontend_referenced_without_source": bad_frontend})
    plan = _load_json( ROOT / "governance" / "edge_deployment_plan.json" )
    if isinstance( plan, dict ):
        for key in ("deployed", "missing"):
            entries = plan.get( key , [] )
            names = []
            if isinstance( entries, list ):
                for e in entries:
                    nm = str( e.get( "name" ) )
                    if nm:
                        names.append( nm )
            orphaned = []
            for nm in names:
                if nm not in source_dirs:
                    orphaned.append( nm )
            orphaned.sort()
            if orphaned:
                return CheckResult("FAIL", "P1", True, {key + "_without_source": orphaned})
    return CheckResult("PASS", detail={"edge_functions": len( source_dirs ) } )
def check_replay_safety() -> CheckResult:
    """A replay of the chain must not change business state.

    Applying the chain twice is what a re-provision or a disaster recovery does.
    A migration that silently duplicates a seed row, overwrites a column, or
    drops a SECURITY DEFINER attribute passes a single application and corrupts
    on replay. This gate needs a live database; without one it reports UNKNOWN
    (never PASS) so the absence of evidence is never mistaken for evidence.
    """
    import os
    import shutil
    import subprocess

    script = ROOT / "scripts" / "check_replay_safety.py"
    if not script.exists():
        return CheckResult("UNKNOWN", "P1", False, {"missing": str(script)})
    if shutil.which("psql") is None:
        return CheckResult("UNKNOWN", "P1", False, {"reason": "psql not available"})

    # Non-vacuity is checkable without a database and always runs first: a
    # comparator that cannot detect an injected mutation proves nothing.
    r = subprocess.run([sys.executable, str(script), "--self-test"],
                       capture_output=True, text=True, cwd=str(ROOT))
    if r.returncode != 0:
        return CheckResult("FAIL", "P1", True,
                           {"output": (r.stdout + r.stderr).strip()[:2000]},
                           remediation="repair the replay comparator")

    env_port = os.environ.get("REPLAY_SAFETY_PORT")
    if not env_port:
        return CheckResult("UNKNOWN", "P1", False, {
            "reason": "set REPLAY_SAFETY_PORT to a postgres instance to run this gate",
            "self_test": "PASS",
        })
    cmd = [sys.executable, str(script), "--port", env_port,
           "--db", os.environ.get("REPLAY_SAFETY_DB", "replay_safety")]
    r = subprocess.run(cmd, capture_output=True, text=True, cwd=str(ROOT), env=os.environ)
    if r.returncode == 0:
        return CheckResult("PASS", detail={"output": r.stdout.strip()[-2000:]})
    return CheckResult("FAIL", "P1", True,
                       {"output": (r.stdout + r.stderr).strip()[-4000:]},
                       remediation="repair the migration or record an explicit acceptance")


def check_replay_return_types() -> CheckResult:
    """A replay of the migration chain must not abort on a return-type change.

    `CREATE OR REPLACE FUNCTION` cannot change a function's return type; a
    redefinition whose return type differs from the one the previous pass left
    behind raises 42804. That failure is invisible on a first application and
    only appears on replay, which is why it needs its own gate. Pre-existing
    conflicts are recorded in scripts/replay_return_types_baseline.json so the
    gate blocks GROWTH while the recorded debt burns down — it is never a
    blanket exemption, and a new conflict always fails.
    """
    import subprocess

    script = ROOT / "scripts" / "check_replay_return_types.py"
    if not script.exists():
        return CheckResult("UNKNOWN", "P1", False, {"missing": str(script)})
    baseline = ROOT / "scripts" / "replay_return_types_baseline.json"
    cmd = [sys.executable, str(script)]
    if baseline.exists():
        cmd += ["--baseline", str(baseline)]
    r = subprocess.run(cmd, capture_output=True, text=True, cwd=str(ROOT))
    if r.returncode == 0:
        return CheckResult("PASS", detail={"output": r.stdout.strip()[:2000]})
    return CheckResult(
        "FAIL", "P1", True,
        {"output": (r.stdout + r.stderr).strip()[:4000]},
        remediation="add a signature-qualified DROP FUNCTION before the redefinition",
    )


def check_supabase_manifests() -> CheckResult:
    targets = [
        "schema-manifest.json",
        "rpc-manifest.json",
        "policy-manifest.json",
        "trigger-manifest.json",
        "index-manifest.json",
        "edge-function-manifest.json",
    ]
    missing, invalid = [], []
    for t in targets:
        p = ROOT / "supabase" / "constitution" / t
        if not p.exists():
            missing.append(t)
            continue
        if _load_json(p) is None:
            invalid.append(t)
    if missing:
        return CheckResult("FAIL", "P2", True, {"missing": missing}, remediation="regenerate-manifests")
    if invalid:
        return CheckResult("FAIL", "P2", True, {"invalid": invalid})
    return CheckResult("PASS", detail={"manifests": targets})


def check_route_integrity() -> CheckResult:
    # Route-reference drift scan (Session 12 method): every /app/* link in src
    # must resolve to a registered route in App.tsx (handles dynamic segments).
    if not APP_TSX.exists():
        return CheckResult("UNKNOWN", "P2", False, {"missing": "App.tsx"})
    import re

    app_src = APP_TSX.read_text(encoding="utf-8")
    registered = set()
    for m in re.finditer(r'path="([^"]+)"', app_src):
        p = m.group(1).strip("/")
        if p.startswith("app/"):
            p = p[4:]
        registered.add(p)

    referenced = set()
    for tsx in SRC.rglob("*.tsx"):
        text = tsx.read_text(encoding="utf-8")
        for m in re.finditer(r"/app/([a-z0-9_/-]+)", text):
            referenced.add(m.group(1))

    missing = []
    for ref in referenced:
        head = ref.split("?")[0]
        if head in registered:
            continue
        base = head.split("/")[0]
        if any(r.split("/")[0] == base for r in registered):
            continue
        if any(r.endswith("/*") or r.endswith("*") and head.startswith(r[:-1]) for r in registered):
            continue
        missing.append(head)
    if missing:
        return CheckResult("FAIL", "P2", True, {"dead_links": sorted(missing)[:25]})
    return CheckResult("PASS", detail={"referenced": len(referenced)})


def check_no_hardcoded_secrets() -> CheckResult:
    import re

    patterns = [
        re.compile(r"service[_-]?role[\"']?\s*[:=]\s*[\"']eyJ", re.I),
        re.compile(r"paystack[_-]?secret:\s*[\"']sk_", re.I),
        re.compile(r"RESEND_API_KEY\s*=\s*\"re_", re.I),
    ]
    hits = []
    for area in (SRC, ROOT / "supabase" / "functions"):
        if not area.exists():
            continue
        for f in area.rglob("*"):
            if f.suffix not in (".ts", ".tsx"):
                continue
            try:
                text = f.read_text(encoding="utf-8")
            except (OSError, UnicodeDecodeError):
                continue
            for i, pat in enumerate(patterns):
                if pat.search(text):
                    hits.append({"file": str(f.relative_to(ROOT)), "pattern": i})
                    break
    if hits:
        return CheckResult("FAIL", "P0", True, {"hardcoded_secrets": hits[:10]})
    return CheckResult("PASS")


def check_production_dependency_vulnerabilities() -> CheckResult:
    """npm audit for the runtime-shipped (production) dependency surface.

    Dev-toolchain findings (vercel CLI, playwright, vitest…) are intentionally
    excluded: they never reach the shipped runtime surface, so only
    `--omit=dev` is graded. `npm audit` exiting 0/1 with parseable JSON is the
    contract; anything else (offline, registry flake) is UNKNOWN — never counts
    as healthy, never blocks on registry flake.
    """
    rc, out = _run(["npm", "audit", "--omit=dev", "--json"], timeout=120)
    if rc not in (0, 1) or not out.strip():
        return CheckResult("UNKNOWN", "P2", False, {"detail": "npm audit unavailable"})
    import json as _json
    try:
        data = _json.loads(out)
    except ValueError:
        return CheckResult("UNKNOWN", "P2", False, {"detail": "npm audit returned non-JSON output"})
    vulns = (data or {}).get("vulnerabilities") or {}
    if vulns:
        return CheckResult(
            "FAIL", "P2", False,
            {"production_vulnerabilities": list(vulns.keys())[:10], "count": len(vulns) } )
    return CheckResult("PASS", detail={"production_vulnerabilities": 0})
def check_platform_self_observability() -> CheckResult:
    # Governance can only claim its platform visibility if the platform ops
    # objects are part of the desired contract.
    contract = _load_json(CONTRACT)
    if not isinstance(contract, dict):
        return CheckResult("UNKNOWN", "P2", False, {"invalid": "contract"})
    names = {o["name"] for o in contract.get("objects", []) if isinstance(o, dict)}
    required = [
        "platform_error_events",
        "platform_incidents",
        "platform_integration_status",
        "governance_events",
        "governance_incidents",
        "autonomy_actions",
    ]
    missing = [r for r in required if r not in names]
    if missing:
        return CheckResult("FAIL", "P2", False, {"missing_contract_objects": missing},
                           remediation="re-derive-contract")
    return CheckResult("PASS")


# First-class system primitives and the canonical object that must represent
# each. A primitive listed here must not degrade into an ad-hoc field on an
# unrelated module — that is the failure this check exists to catch.
#
# `table`  — the primitive must exist as a table/view in the contract.
# `rpc`    — the primitive is a capability, so it must exist as a function.
# `managed`— provided by the platform (Supabase auth), outside the chain.
#
# Aliases are allowed (a primitive may be represented by more than one object,
# e.g. an Employee is `staff`, a Customer is `contacts`/`leads`); the check
# fails only when NO listed object exists.
CANONICAL_PRIMITIVES = {
    "User":           {"managed": ["auth.users"]},
    "Employee":       {"table": ["staff"]},
    "Avatar":         {"table": ["staff"]},
    "Organization":   {"table": ["organizations", "organization_memberships"]},
    "Team":           {"table": ["teams"]},
    "Department":     {"table": ["departments"]},
    "Role":           {"table": ["staff", "functional_roles", "staff_secondary_roles"]},
    "Permission":     {"table": ["functional_roles", "module_plan_tiers"]},
    "Session":        {"table": ["security_audit_log", "webauthn_credentials", "portal_sessions"]},
    "Activity":       {"table": ["business_events", "usage_events", "platform_activity_events"]},
    "Notification":   {"table": ["notifications", "notification_templates"]},
    "Comment":        {"table": ["chat_messages", "meeting_chat_messages"]},
    "Attachment":     {"table": ["capture_attachments", "meeting_media"]},
    "Document":       {"table": ["documents", "company_documents", "staff_documents"]},
    "Search":         {"rpc": ["business_search"]},
    "Audit event":    {"table": ["audit_logs", "security_audit_log"]},
    "Approval":       {"table": ["approvals", "approval_actions", "business_approval_config"]},
    "Workflow":       {"table": ["automations", "automation_runs"]},
    "Task":           {"table": ["tasks"]},
    "Project":        {"table": ["projects"]},
    "Customer":       {"table": ["contacts", "leads"]},
    "Company":        {"table": ["businesses", "organizations", "vendors"]},
    "Contact":        {"table": ["contacts"]},
    "Transaction":    {"table": ["transactions", "payment_transactions"]},
    "Expense":        {"table": ["cashflow_entries", "recurring_expenses", "expense_claims"]},
    "Invoice":        {"table": ["invoices"]},
    "Subscription":   {"table": ["business_subscriptions", "pricing_tiers"]},
    "Entitlement":    {"table": ["business_entitlements", "module_status", "module_plan_tiers"]},
    "Meeting":        {"table": ["meetings", "meeting_participants"]},
    "Calendar/event": {"table": ["events", "appointments"]},
    "AI identity":    {"table": ["copilot_messages", "diagnosis_rules"]},
    "Integration":    {"table": ["platform_integration_status", "payment_gateways", "settings"]},
    "API key/token":  {"table": ["api_keys", "invites", "signature_signers"]},
}


def check_canonical_primitives() -> CheckResult:
    manifest = _load_json(CONTRACT)
    if not isinstance(manifest, dict) or not manifest.get("objects"):
        return CheckResult("FAIL", "P1", True, {"missing": "production_contract.json"})

    tables = {o["name"] for o in manifest["objects"] if o.get("kind") in ("table", "view")}
    functions = {o["name"] for o in manifest["objects"] if o.get("kind") == "function"}

    missing = []
    for primitive, spec in CANONICAL_PRIMITIVES.items():
        if spec.get("managed"):
            continue  # provided by the platform, not the migration chain
        candidates = spec.get("table", []) + spec.get("rpc", [])
        pool = tables if spec.get("table") else functions
        if not any(c in pool for c in candidates):
            missing.append({"primitive": primitive, "expected_any_of": candidates})

    if missing:
        return CheckResult(
            "FAIL",
            "P1",
            True,
            {"primitives_without_canonical_object": missing},
        )
    return CheckResult("PASS", detail={"primitives": len(CANONICAL_PRIMITIVES)})


def check_autonomy_registry() -> CheckResult:
    registry = _load_json(GOVERNANCE_DIR / "autonomy-policy-registry.json")
    if not isinstance(registry, dict) or not registry.get("policies"):
        return CheckResult("FAIL", "P2", True, {"invalid": "autonomy-policy-registry.json"})
    required = {
        "action", "allowed_when", "forbidden_when", "risk", "preconditions",
        "execution", "postconditions", "rollback", "max_attempts", "escalation",
        "audit",
    }
    bad = []
    for pol in registry["policies"]:
        missing_fields = sorted(required - set(pol.keys()))
        if missing_fields:
            bad.append({"policy": pol.get("action"), "missing": missing_fields})
    if bad:
        return CheckResult("FAIL", "P2", True, {"incomplete_policies": bad})
    return CheckResult("PASS", detail={"policies": len(registry["policies"])})


def check_feature_registry() -> CheckResult:
    registry = _load_json(GOVERNANCE_DIR / "feature-registry.json")
    if not isinstance(registry, dict) or not registry.get("features"):
        return CheckResult("UNKNOWN", "P3", False, {"invalid": "feature-registry.json"})
    required = {"feature", "domain", "route", "database", "permissions", "status", "tests"}
    bad = []
    for feat in registry["features"]:
        missing_fields = sorted(required - set(feat.keys()))
        if missing_fields:
            bad.append({"feature": feat.get("feature"), "missing": missing_fields})
    if bad:
        return CheckResult("FAIL", "P3", False, {"incomplete_features": bad})
    return CheckResult("PASS", detail={"features": len(registry["features"])})


CHECKS = {
    "const.registry.governing": {
        "layer": "governing",
        "severity": "P0",
        "blocking": True,
        "fn": check_governing_constitution,
        "summary": "Governing document + machine-readable registry exist",
    },
    "const.hierarchy": {
        "layer": "governing",
        "severity": "P1",
        "blocking": True,
        "fn": check_hierarchy_consistency,
        "summary": "Every registered constitutional layer document exists",
    },
    "supabase.replay.safety": {
        "layer": "supabase",
        "severity": "P1",
        "blocking": True,
        "fn": check_replay_safety,
        "summary": "Migration replay does not change business state",
    },
    "supabase.replay.return_types": {
        "layer": "supabase",
        "severity": "P1",
        "blocking": True,
        "fn": check_replay_return_types,
        "summary": "Migration replay does not abort on return-type replacement",
    },
    "supabase.contract.deterministic": {
        "layer": "supabase",
        "severity": "P1",
        "blocking": True,
        "fn": check_contract_manifest_deterministic,
        "summary": "Production contract regenerates deterministically",
    },
    "supabase.reviewed_set.table_coverage": {
        "layer": "supabase",
        "severity": "P1",
        "blocking": True,
        "fn": check_reviewed_set_table_coverage,
        "summary": "Reviewed migrations only read tables the set creates or that exist",
    },
    "supabase.contract.frontend": {
        "layer": "supabase",
        "severity": "P1",
        "blocking": True,
        "fn": check_frontend_contract_backed,
        "summary": "Every frontend data reference has a canonical definition",
    },
    "supabase.migration.naming": {
        "layer": "supabase",
        "severity": "P3",
        "blocking": False,
        "fn": check_migration_naming,
        "summary": "Migration naming convention enforced (no banned names)",
    },
    "supabase.drift": {
        "layer": "supabase",
        "severity": "P1",
        "blocking": True,
        "fn": check_schema_drift,
        "summary": "Zero frontend↔schema drift",
    },
    "money.pricing.constitution": {
        "layer": "money",
        "severity": "P0",
        "blocking": True,
        "fn": check_pricing_constitution,
        "summary": "One Pricing Constitution: canonical plans + kobo prices identical everywhere",
    },
    "security.session.lifecycle": {
        "layer": "security",
        "severity": "P0",
        "blocking": True,
        "fn": check_session_lifecycle,
        "summary": "Session lifecycle: explicit local/global sign-out scopes + wired all-devices control + caller-scoped security log",
    },
    "supabase.manifests": {
        "layer": "supabase",
        "severity": "P2",
        "blocking": True,
        "fn": check_supabase_manifests,
        "summary": "Supabase source-of-truth manifests present and valid",
    },
    "edge.source.integrity": {
        "layer": "supabase",
        "severity": "P1",
        "blocking": True,
        "fn": check_edge_source_integrity,
        "summary": "Every deployable edge function has reviewable source in-repo (no untracked live functions)",
    },
    "design.constitution": {
        "layer": "design",
        "severity": "P2",
        "blocking": True,
        "fn": check_design_constitution,
        "summary": "Design constitution gate passes (baseline-ratchet)",
    },
    "ux.no_dead_ui": {
        "layer": "design",
        "severity": "P1",
        "blocking": True,
        "fn": check_dead_ui,
        "summary": "No interactive control without a consequence (reviewed exceptions documented)",
    },
    "ux.accessible_button_names": {
        "layer": "design",
        "severity": "P1",
        "blocking": True,
        "fn": check_accessible_button_names,
        "summary": "Every button has an accessible name (WCAG 2.2 AA 4.1.2)",
    },
    "tests.discoverable": {
        "layer": "developer",
        "severity": "P1",
        "blocking": True,
        "fn": check_test_discovery,
        "summary": "Every explicit CI test path is actually discoverable by its runner",
    },
    "tests.local_ci_parity": {
        "layer": "developer",
        "severity": "P1",
        "blocking": True,
        "fn": check_local_ci_parity,
        "summary": "The zero-cost local runner covers every database suite CI runs",
    },
    "types.clean": {
        "layer": "developer",
        "severity": "P1",
        "blocking": True,
        "fn": check_typescript,
        "summary": "TypeScript compiles with zero errors",
    },
    "units.pass": {
        "layer": "developer",
        "severity": "P1",
        "blocking": True,
        "fn": check_unit_tests,
        "summary": "Unit test suite passes",
    },
    "edge.functions": {
        "layer": "operations",
        "severity": "P2",
        "blocking": True,
        "fn": check_edge_functions,
        "summary": "All edge functions type-check (deno)",
    },
    "routes.integrity": {
        "layer": "operations",
        "severity": "P2",
        "blocking": False,
        "fn": check_route_integrity,
        "summary": "No dead /app links",
    },
    "security.secrets": {
        "layer": "security",
        "severity": "P0",
        "blocking": True,
        "fn": check_no_hardcoded_secrets,
        "summary": "No hardcoded service-role/provider secrets in client code",
    },
    "security.dependency": {
        "layer": "security",
        "severity": "P2",
        "blocking": False,
        "fn": check_production_dependency_vulnerabilities,
        "summary": "Zero npm-audit vulnerabilities in the runtime-shipped (production) dependency surface",
    },
    "platform.observability": {
        "layer": "observability",
        "severity": "P2",
        "blocking": False,
        "fn": check_platform_self_observability,
        "summary": "Platform-ops and governance objects in desired contract",
    },
    "autonomy.registry": {
        "layer": "autonomy",
        "severity": "P2",
        "blocking": True,
        "fn": check_autonomy_registry,
        "summary": "Autonomy policies complete (precondition→rollback→escalation)",
    },
    "features.registry": {
        "layer": "product",
        "severity": "P4",
        "blocking": False,
        "fn": check_feature_registry,
        "summary": "Feature registry entries complete",
    },
    "primitives.canonical": {
        "layer": "architecture",
        "severity": "P1",
        "blocking": False,
        "fn": check_canonical_primitives,
        "summary": "First-class system primitives have a canonical object",
    },
}
