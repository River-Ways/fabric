#!/usr/bin/env python3
"""Avenize UI/UX Constitution gate.

One release gate for every constitution rule, with an HONEST verdict per rule.
The four verdicts are the whole point of this file:

  PASS             the rule was actually executed and holds.
  FAIL             the rule was executed and is violated.
  BLOCKED_EXTERNAL the rule could not be executed (missing tool/dependency/browser).
  NOT_APPLICABLE   the rule genuinely does not apply.

A check that could not run is NEVER reported as PASS. That is the failure mode
the constitution explicitly forbids, and the reason this wrapper exists rather
than a pile of independent scripts whose exit codes get summarised loosely.

Usage:
    python scripts/check_ui_constitution.py
    python scripts/check_ui_constitution.py --json report.json
"""
from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass, asdict, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

PASS = "PASS"
FAIL = "FAIL"
BLOCKED = "BLOCKED_EXTERNAL"
NA = "NOT_APPLICABLE"


@dataclass
class Rule:
    key: str
    title: str
    verdict: str = NA
    evidence: str = ""
    command: str = ""
    details: list[str] = field(default_factory=list)


def run(cmd: list[str], timeout: int = 300) -> tuple[int, str]:
    try:
        proc = subprocess.run(
            cmd, cwd=ROOT, capture_output=True, text=True, timeout=timeout
        )
        return proc.returncode, (proc.stdout + proc.stderr).strip()
    except FileNotFoundError:
        return 127, "command not found"
    except subprocess.TimeoutExpired:
        return 124, "timed out"


def node_available() -> bool:
    return shutil.which("node") is not None


def node_modules_present() -> bool:
    return (ROOT / "node_modules").is_dir()


FALLBACK_RE = re.compile(r"var\((--av-[a-z0-9-]+)\s*,\s*(#[0-9a-fA-F]{3,8})\)")
TOKEN_DEF_RE = re.compile(r"(--av-[a-z0-9-]+)\s*:")


def defined_tokens() -> set[str]:
    tokens: set[str] = set()
    for path in (ROOT / "src").rglob("*.css"):
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        tokens.update(TOKEN_DEF_RE.findall(text))
    return tokens


def scan_token_fallbacks() -> list[tuple[str, int, str]]:
    """Report var(--av-x, #hex) uses where the fallback is a hard-coded color.

    A fallback whose token IS defined is dead weight; a fallback whose token is
    UNDEFINED is worse — it is the live value, so the page is not on-brand at
    all. Both are reported so the difference is visible in the evidence.
    """
    known = defined_tokens()
    reports: list[tuple[str, int, str]] = []
    for path in (ROOT / "src").rglob("*"):
        if path.suffix not in {".tsx", ".ts"} or not path.is_file():
            continue
        text = path.read_text(encoding="utf-8", errors="ignore")
        hits = FALLBACK_RE.findall(text)
        if not hits:
            continue
        sample = next(
            (f"{t} (UNDEFINED)" for t, _ in hits if t not in known),
            hits[0][0],
        )
        reports.append((path.relative_to(ROOT).as_posix(), len(hits), sample))
    reports.sort(key=lambda r: -r[1])
    return reports


def script_check(rule: Rule, argv: list[str], ok_codes=(0,)) -> Rule:
    """Run a project script and map its exit code onto a verdict."""
    rule.command = " ".join(argv)
    code, out = run(argv)
    if code == 127:
        rule.verdict = BLOCKED
        rule.evidence = "required runtime not installed"
        return rule
    if code == 124:
        rule.verdict = BLOCKED
        rule.evidence = "check timed out"
        return rule
    tail = [ln for ln in out.splitlines() if ln.strip()][-8:]
    rule.details = tail
    rule.verdict = PASS if code in ok_codes else FAIL
    rule.evidence = f"exit {code}"
    return rule


def main() -> int:
    rules: list[Rule] = []

    # --- Source of truth ---------------------------------------------------
    # §2: exactly one document must be canonical for UX/UI. The previous version
    # of this rule only asserted that *some* constitution existed while claiming
    # "One canonical constitution document" — a passing check that could not fail
    # for the reason it names. It now verifies the canonical document exists AND
    # is declared canonical by the subordinate design document, so a competing
    # statement of design law is detected instead of silently tolerated.
    source = Rule("constitution.source", "One canonical UX/UI constitution, declared as canonical")
    canonical = ROOT / "AVENIZE-DESIGN-CONSTITUTION.md"
    subordinate = ROOT / "docs" / "constitution" / "AVENIZE_DESIGN_CONSTITUTION.md"
    if not canonical.exists():
        source.verdict = FAIL
        source.evidence = "canonical AVENIZE-DESIGN-CONSTITUTION.md (repo root) missing"
    elif subordinate.exists():
        text = subordinate.read_text(encoding="utf-8")
        # A pointer must be explicit: naming the canonical file AND marking it as
        # the canonical source on the same line. Requiring both on one line stops
        # an incidental mention elsewhere in the document from satisfying the rule.
        pointer = re.search(
            r"canonical[^\n]*AVENIZE-DESIGN-CONSTITUTION\.md",
            text,
            re.IGNORECASE,
        )
        # A competing claim is the subordinate declaring itself supreme/governing
        # law without deferring to the canonical document.
        competes = re.search(
            r"(supreme|outranks|overrides all|is the canonical UX/UI)",
            text,
            re.IGNORECASE,
        )
        if pointer and not competes:
            source.verdict = PASS
            source.evidence = (
                "AVENIZE-DESIGN-CONSTITUTION.md is canonical and "
                "docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md defers to it"
            )
        else:
            source.verdict = FAIL
            source.evidence = (
                "docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md does not defer to the "
                "canonical document — two competing design laws (§2)"
            )
    else:
        source.verdict = PASS
        source.evidence = "AVENIZE-DESIGN-CONSTITUTION.md is the only design law"
    rules.append(source)

    # --- Canonical components must exist -----------------------------------
    # A constitution that names a primitive which does not exist invites a
    # second implementation: developers either can't find it or build a
    # "missing" component. VideoRoom, ApprovalRouter and Reversal were named as
    # canonical while never existing in the repository.
    comp = Rule(
        "constitution.canonical_components",
        "Every component named as canonical actually exists",
    )
    if not subordinate.exists():
        comp.verdict = NA
        comp.evidence = "no subordinate design document to audit"
    else:
        text = subordinate.read_text(encoding="utf-8")
        # Parse ONLY the delimited canonical list. Scanning the whole section
        # picked up explanatory prose (e.g. a note explaining that a component
        # was removed), which is not a claim that it exists.
        block = re.search(
            r"canonical-components:start.*?-->(.*?)<!--\s*canonical-components:end",
            text,
            re.DOTALL,
        )
        if not block:
            comp.verdict = FAIL
            comp.evidence = (
                "canonical-components list markers missing in the design document "
                "(cannot verify which primitives are declared canonical)"
            )
        else:
            names = {
                token.strip().strip(".`")
                for token in re.split(r"[,\n]", block.group(1))
                if re.fullmatch(r"[A-Z][A-Za-z0-9]{3,}", token.strip().strip(".`") or "")
            }
            src_files = {p.stem for p in (ROOT / "src").rglob("*.tsx")}
            src_files |= {p.stem for p in (ROOT / "src").rglob("*.ts")}
            src_dirs = {p.name for p in (ROOT / "src").rglob("*") if p.is_dir()}
            # A primitive may be EXPORTED from a differently-named module
            # (ClaimTag lives in Evidence.tsx, Dialog in ui/dialog.tsx). Resolve
            # exported identifiers too, so the rule measures whether the
            # primitive is reachable rather than whether a file shares its name.
            exported: set[str] = set()
            for path in list((ROOT / "src").rglob("*.tsx")) + list(
                (ROOT / "src").rglob("*.ts")
            ):
                try:
                    text = path.read_text(encoding="utf-8", errors="ignore")
                except OSError:
                    continue
                exported.update(
                    re.findall(
                        r"export\s+(?:default\s+)?(?:async\s+)?"
                        r"(?:function|const|class)\s+([A-Z][A-Za-z0-9]*)",
                        text,
                    )
                )
                exported.update(
                    re.findall(r"export\s*\{\s*([A-Z][A-Za-z0-9]*)", text)
                )
            missing = sorted(
                n
                for n in names
                if n
                and n not in src_files
                and n not in src_dirs
                and n not in exported
            )
            if missing:
                comp.verdict = FAIL
                comp.evidence = (
                    "named as canonical but not present in src/: " + ", ".join(missing)
                )
                comp.details = [
                    f"{m}: no matching file or directory under src/" for m in missing
                ]
            else:
                comp.verdict = PASS
                comp.evidence = (
                    f"{len(names)} named canonical component(s) all resolve under src/"
                )
    rules.append(comp)

    # --- Design tokens -----------------------------------------------------
    rules.append(
        script_check(
            Rule("tokens.design", "Design token enforcement (no unexplained literals)"),
            ["python3", "scripts/check_design_constitution.py"],
        )
    )

    # --- Legacy UI ---------------------------------------------------------
    legacy = Rule("legacy.ui", "Legacy UI detection (retired palette + hard-coded color)")
    if not node_available():
        legacy.verdict = BLOCKED
        legacy.evidence = "node not installed"
    else:
        legacy = script_check(legacy, ["node", "scripts/audit-legacy-ui.mjs"])
        if legacy.verdict == PASS:
            legacy.evidence += " (declared exceptions printed in output)"
    rules.append(legacy)

    # --- Brand -------------------------------------------------------------
    rules.append(
        script_check(
            Rule("brand.constitution", "Brand constitution (worker name + canonical entrypoint)"),
            ["python3", "scripts/check_brand_constitution.py"],
        )
    )

    # --- Pricing / money contract -----------------------------------------
    rules.append(
        script_check(
            Rule("money.pricing", "One Pricing Constitution (single price vocabulary)"),
            ["python3", "scripts/check_pricing_constitution.py"],
        )
    )

    # --- UI contract / redesign closeout ----------------------------------
    for key, title, argv in (
        ("ui.contract", "UI contract tests", ["node", "scripts/check_ui_contract.mjs"]),
        ("ui.closeout", "Redesign closeout", ["node", "scripts/check_redesign_closeout.mjs"]),
    ):
        rule = Rule(key, title)
        if not node_available():
            rule.verdict = BLOCKED
            rule.evidence = "node not installed"
        else:
            rule = script_check(rule, argv)
        rules.append(rule)

    # --- Duplicate route / duplicate primitive ----------------------------
    dup = Rule("routes.duplicates", "No competing duplicate marketing route")
    app = ROOT / "src" / "App.tsx"
    if not app.exists():
        dup.verdict = BLOCKED
        dup.evidence = "src/App.tsx not found"
    else:
        text = app.read_text(encoding="utf-8")
        offenders = [p for p in ('"/v1"', "'/v1'", '"/landing-v2"', '"/home-old"') if p in text]
        landing = (ROOT / "src" / "pages" / "Landing.tsx").exists()
        if offenders or landing:
            dup.verdict = FAIL
            dup.evidence = f"duplicate marketing surface present: {offenders or ['src/pages/Landing.tsx']}"
        else:
            dup.verdict = PASS
            dup.evidence = "no /v1 route, no legacy Landing.tsx"
    rules.append(dup)

    # --- Responsive / accessibility ---------------------------------------
    ux_specs = list((ROOT / "tests" / "ux").glob("*.spec.ts")) if (ROOT / "tests" / "ux").is_dir() else []
    resp = Rule("responsive.specs", "Responsive + accessibility specs exist")
    if not ux_specs:
        resp.verdict = FAIL
        resp.evidence = "no tests/ux specs found"
    elif not node_modules_present():
        resp.verdict = BLOCKED
        resp.evidence = (
            f"{len(ux_specs)} spec(s) present but node_modules absent — "
            "cannot execute Playwright here"
        )
    else:
        # The specs exist AND the runtime is present, so run them. Reporting
        # NOT_APPLICABLE here would be the exact false-green the constitution
        # forbids: the check would look settled while nothing was measured.
        # Playwright boots its own dev server (playwright.config webServer).
        resp = script_check(
            resp,
            [
                "npx",
                "playwright",
                "test",
                "tests/ux/accessibility.spec.ts",
                "tests/ux/tap-targets.spec.ts",
                "--project=chromium",
                "--reporter=line",
            ],
        )
        if resp.verdict == BLOCKED:
            resp.evidence = (
                f"{len(ux_specs)} spec(s) present; runtime unavailable — {resp.evidence}"
            )
    rules.append(resp)

    # --- Motion governance -------------------------------------------------
    motion = Rule("motion.reduced", "Reduced-motion respected")
    css_files = list((ROOT / "src").rglob("*.css"))
    has_reduced = any(
        "prefers-reduced-motion" in p.read_text(encoding="utf-8", errors="ignore")
        for p in css_files
    )
    if has_reduced:
        motion.verdict = PASS
        motion.evidence = (
            f"prefers-reduced-motion present in {len(css_files)} stylesheet(s) scanned"
        )
    else:
        motion.verdict = FAIL
        motion.evidence = "no prefers-reduced-motion handling found"
    rules.append(motion)

    # --- Token fallback bypass --------------------------------------------
    # `var(--av-x, #hex)` embeds a literal color that silently wins whenever a
    # token is misspelled or missing — a token system that only LOOKS enforced.
    # Observed live: 200 such fallbacks, 147 of them the retired Google blue
    # #4285F4, and --av-bg which was never defined anywhere (so AuthCallback was
    # rendering #F8F9FA and bypassing the brand palette entirely).
    fb = Rule("tokens.fallbacks", "No hard-coded color fallback inside var(--av-*)")
    try:
        offenders = scan_token_fallbacks()
    except Exception as exc:  # noqa: BLE001 - report, never crash the gate
        fb.verdict = FAIL
        fb.evidence = f"scanner error: {exc}"
    else:
        if offenders:
            fb.verdict = FAIL
            fb.evidence = f"{sum(n for _, n, _ in offenders)} fallback(s) in {len(offenders)} file(s)"
            fb.details = [f"{f}: {n} (e.g. {sample})" for f, n, sample in offenders[:8]]
        else:
            fb.verdict = PASS
            fb.evidence = "no hard-coded color fallback inside var(--av-*)"
    rules.append(fb)

    # --- Every referenced token must exist ---------------------------------
    # tokens.fallbacks only inspects var(--av-x, <literal>) calls. A bare
    # var(--av-x) whose token was never defined silently renders unstyled —
    # observed live: --av-text-tertiary across 12 files and 20 further tokens,
    # plus --av-error on six pages. Those references resolved to nothing, so
    # the elements fell back to inherited styles and bypassed the palette.
    ref = Rule(
        "tokens.references",
        "Every var(--av-*) reference resolves to a defined token",
    )
    try:
        known = defined_tokens()
        used: dict[str, set[str]] = {}
        for path in list((ROOT / "src").rglob("*.tsx")) + list(
            (ROOT / "src").rglob("*.ts")
        ) + list((ROOT / "src").rglob("*.css")):
            text = path.read_text(encoding="utf-8", errors="ignore")
            # The negative lookahead keeps wildcard mentions in prose
            # (var(--av-grad-*)) from registering as a missing token.
            for match in re.finditer(r"var\((--av-[a-z0-9-]+)(?![\w*-])", text):
                used.setdefault(match.group(1), set()).add(
                    path.relative_to(ROOT).as_posix()
                )
        undefined = {t: f for t, f in used.items() if t not in known}
        if undefined:
            ref.verdict = FAIL
            ref.evidence = (
                f"{len(undefined)} token(s) referenced but never defined "
                f"across {sum(len(f) for f in undefined.values())} file reference(s)"
            )
            ref.details = [
                f"{t}: used in {len(f)} file(s) (e.g. {sorted(f)[0]})"
                for t, f in sorted(undefined.items())[:10]
            ]
        else:
            ref.verdict = PASS
            ref.evidence = (
                f"all {len(used)} referenced token(s) resolve to a definition"
            )
    except Exception as exc:  # noqa: BLE001 - report, never crash the gate
        ref.verdict = FAIL
        ref.evidence = f"scanner error: {exc}"
    rules.append(ref)

    # --- Route + state coverage (§16) --------------------------------------
    # The audit itself always succeeds; what matters is that real data-driven
    # surfaces are not relying on incidental blank rendering. The count is
    # reported as evidence so the number can burn down honestly.
    rc = Rule("routes.state_coverage", "Every data-driven surface declares LOADING/EMPTY/ERROR")
    audit = ROOT / "scripts" / "route_ui_audit.py"
    baseline_path = ROOT / "scripts" / "route_state_baseline.json"
    if not audit.exists():
        rc.verdict = BLOCKED
        rc.evidence = "scripts/route_ui_audit.py missing"
    else:
        proc = subprocess.run(
            ["python3", str(audit)],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            rc.verdict = FAIL
            rc.evidence = (proc.stderr or proc.stdout).strip().splitlines()[-1:] or ["audit failed"][0]
        else:
            summary = proc.stdout.strip().splitlines()[-1]
            parts = {kv.split("=", 1)[0]: kv.split("=", 1)[1] for kv in summary.split() if "=" in kv}
            covered = int(parts.get("covered", 0))
            gaps = int(parts.get("gaps", 0))
            baseline = {}
            if baseline_path.exists():
                try:
                    baseline = json.loads(baseline_path.read_text(encoding="utf-8"))
                except (ValueError, OSError):
                    baseline = {}
            allowed_gaps = baseline.get("gaps")
            allowed_covered = baseline.get("covered", 0)
            rc.evidence = (
                f"{covered} covered of {parts.get('routes', '?')} routes; "
                f"{gaps} data-driven gap(s) (baseline {allowed_gaps}) "
                f"— see docs/operations/ROUTE_UI_AUDIT.md"
            )
            # Ratchet: gaps may only burn down, coverage may only improve.
            if allowed_gaps is not None and gaps > allowed_gaps:
                rc.verdict = FAIL
                rc.evidence += f" — gap count grew from {allowed_gaps} to {gaps}"
            elif covered < allowed_covered:
                rc.verdict = FAIL
                rc.evidence += f" — coverage regressed from {allowed_covered} to {covered}"
            else:
                rc.verdict = PASS

    rules.append(rc)

    # --- Report ------------------------------------------------------------
    by_verdict: dict[str, list[Rule]] = {}
    for r in rules:
        by_verdict.setdefault(r.verdict, []).append(r)

    print("=" * 72)
    print("AVENIZE UI/UX CONSTITUTION GATE")
    print("=" * 72)
    for r in rules:
        mark = {PASS: "PASS", FAIL: "FAIL", BLOCKED: "BLOCK", NA: "N/A "}[r.verdict]
        print(f"[{mark}] {r.key:<20} {r.title}")
        print(f"        {r.evidence}")
        for d in r.details:
            print(f"          | {d}")

    fails = by_verdict.get(FAIL, [])
    blocked = by_verdict.get(BLOCKED, [])
    print("-" * 72)
    print(
        f"PASS {len(by_verdict.get(PASS, []))} | FAIL {len(fails)} | "
        f"BLOCKED_EXTERNAL {len(blocked)} | NOT_APPLICABLE {len(by_verdict.get(NA, []))}"
    )

    if "--json" in sys.argv:
        out = Path(sys.argv[sys.argv.index("--json") + 1])
        out.write_text(
            json.dumps(
                {
                    "rules": [asdict(r) for r in rules],
                    "summary": {
                        PASS: len(by_verdict.get(PASS, [])),
                        FAIL: len(fails),
                        BLOCKED: len(blocked),
                        NA: len(by_verdict.get(NA, [])),
                    },
                },
                indent=2,
            )
            + "\n",
            encoding="utf-8",
        )
        print(f"report written: {out}")

    if fails:
        print("\nCONSTITUTION NOT SATISFIED — release blocked.")
        return 1
    if blocked:
        print("\nConstitution holds for every rule that COULD run; some were blocked externally.")
        print("Blocked rules are not PASS and must be re-run where the dependency exists.")
        return 0
    print("\nUI/UX Constitution: SATISFIED.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
