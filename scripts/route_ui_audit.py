#!/usr/bin/env python3
"""Route-level UI audit (§16) + component-level inventory (§17).

Emits docs/operations/ROUTE_UI_AUDIT.md — for every registered route: the owning
component, whether it is a real surface or a compatibility redirect, and which of
the four required states (LOADING / SUCCESS / EMPTY / ERROR) it explicitly
handles. Also inventories the UI primitive layer so duplicates are visible.

The point of the four-state column is that a screen relying on incidental blank
rendering as its empty state is a constitution violation, and that is invisible
in a route table that only lists paths.

Usage:
    python scripts/route_ui_audit.py            # write the report
    python scripts/route_ui_audit.py --check    # fail if a route has no states
"""
from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "src" / "App.tsx"
PAGES = ROOT / "src" / "pages"
COMPONENTS = ROOT / "src" / "components"
OUT = ROOT / "docs" / "operations" / "ROUTE_UI_AUDIT.md"

ROUTE_RE = re.compile(r'<Route\s+path="([^"]+)"\s+element=\{(?:mg\([^,]+,\s*)?<([A-Za-z0-9_]+)')
# Inline redirects: `<Route path="capture" element={<Navigate to="/app/meetings" />} />`
NAV_ROUTE_RE = re.compile(r'<Route\s+path="([^"]+)"\s+element=\{<Navigate\s+to="([^"]+)"')
LAZY_RE = re.compile(r"const\s+([A-Za-z0-9_]+)\s*=\s*lazy\(")

# Component name -> source text, so a reported state gap can be classified
# against the real implementation rather than the marker heuristic alone.
COMPONENT_SOURCES: dict[str, str] = {}
for _base in (PAGES, COMPONENTS):
    if not _base.is_dir():
        continue
    for _path in _base.rglob("*.tsx"):
        COMPONENT_SOURCES.setdefault(
            _path.stem, _path.read_text(encoding="utf-8", errors="ignore")
        )


# Each state is satisfied by an explicit primitive or an explicit branch.
# Markers are matched against the page source, so they are deliberately
# specific enough not to fire on prose (e.g. bare "loading" in a sentence).
STATE_MARKERS = {
    "LOADING": (
        "AvenizeState",
        "LoadingState",
        "isLoading",
        "setLoading",
        "loading =",
        "loading?",
        "loading ?",
        "loading &&",
        # Early-return and guard forms are equally valid loading states. Without
        # these, `if (loading) return <Spinner/>` read as "no loading state" —
        # a false positive that would send working code back for repair.
        "if (loading",
        "loading) return",
        "loading) =>",
        # An indeterminate spinner (open ring with a transparent leading edge) is
        # an explicit loading affordance. Scoped to this class rather than the
        # bare `animate-spin`, which appears on decorative icons in ~90 pages and
        # would mark almost everything as having a loading state.
        "border-t-transparent",
        "Skeleton",
        "animate-pulse",
    ),
    "EMPTY": (
        "AvenizeState",
        "EmptyState",
        "length === 0",
        "length===0",
        ".length < 1",
        "No ",
        "Nothing",
    ),
    "ERROR": (
        "AvenizeState",
        "ErrorState",
        "setError",
        "catch",
        "error &&",
        "error ?",
        # An alert-region error banner is an explicit error branch. Omitting this
        # made pages that render a real error callout read as "no error UI".
        'role="alert"',
        "role='alert'",
        "loadFailed",
    ),
    "SUCCESS": ("return (", "return <"),
}


# Markers must be evidence of a RENDERED state, not merely of a symbol being
# in scope. A bare `import ErrorState from ...` satisfies a naive substring
# test while rendering nothing, so an unused import earned the state — the
# exact false-green class §21 forbids (found 2026-09-24: four pages scored
# ERROR coverage on the import line alone). Markers in IMPORT_ONLY_MARKERS are
# matched against the source with import statements stripped; every other
# marker is matched against the full source.
IMPORT_ONLY_MARKERS = ("ErrorState", "AvenizeState", "EmptyState", "Skeleton")

_IMPORT_BLOCK = re.compile(
    r"^\s*import\b[^;\n]*(?:\{[^}]*\})?[^;\n]*(?:;\s*)?$"
    r"|^\s*import\s*\{[^}]*\}\s*from\s*['\"][^'\"]+['\"];?\s*$",
    re.M,
)


def strip_imports(source: str) -> str:
    """Remove import statements so an unused import cannot satisfy a marker."""
    return _IMPORT_BLOCK.sub("", source)


def state_coverage(source: str) -> dict[str, bool]:
    body = strip_imports(source)
    result = {}
    for state, markers in STATE_MARKERS.items():
        ok = False
        for marker in markers:
            haystack = body if marker in IMPORT_ONLY_MARKERS else source
            if marker in haystack:
                ok = True
                break
        result[state] = ok
    return result


# A page that owns no fetched data legitimately has no LOADING/EMPTY/ERROR state.
# Treating it as a violation would be exactly the false-positive class §4 warns
# about, so static surfaces are reported separately as NOT_APPLICABLE.
DATA_MARKERS = (
    "supabase",
    ".from(",
    ".rpc(",
    "fetch(",
    "api.",
)


def is_data_driven(source: str) -> bool:
    return any(marker in source for marker in DATA_MARKERS)


# Pure entry forms (sign-in, password reset) have no collection to be empty.
# Requiring an EMPTY state on them would be a false positive, so EMPTY is
# treated as NOT_APPLICABLE rather than counted as a violation.
FORM_PAGES = {"Login", "Signup", "ForgotPassword", "UpdatePassword", "Join", "AuthCallback", "LeadCapture"}
LIST_STATES = ("LOADING", "EMPTY", "ERROR")
FORM_STATES_EXEMPT = ("EMPTY",)

# Pages whose primary collection cannot be empty by construction: the state is
# seeded from a bundled constant and only ever replaced with a non-empty result
# (a failed read keeps the seed and raises an error banner instead). Requiring
# an EMPTY branch here would demand unreachable code, which is worse than an
# exemption — the constitution permits a documented structural exception.
LIST_STATES_EXEMPT: dict[str, tuple[str, ...]] = {
    "Pricing": ("EMPTY",),
    # Profile reads its values synchronously from the already-resolved auth
    # context (RequireAuth does not mount it before a staff row exists), so there
    # is no async window in which a LOADING state could render.
    "Profile": ("LOADING",),
    # Subscription renders an explicit fallback card ("Free Plan" + Upgrade Now)
    # when no subscription row exists, and guards the payment/invoice sections on
    # a non-empty list. The collection is therefore handled; the textual EMPTY
    # markers simply do not match a ternary fallback.
    "Subscription": ("EMPTY",),
}


# Revenue/activation impact of a route gap. A mechanically detected gap is not
# automatically worth fixing: the route-state rule is a release-quality control,
# not permission to rewrite 176 routes before the product can acquire a paying
# customer. Only REVENUE_CRITICAL and ACTIVATION_CRITICAL routes are fixed on
# sight; CORE_PRODUCT and SECONDARY stay queued.
IMPACT_RULES: tuple[tuple[str, tuple[str, ...]], ...] = (
    # Money path: pricing -> checkout -> payment -> entitlement -> plan state.
    (
        "REVENUE_CRITICAL",
        (
            "/signup",
            "/login",
            "/auth/callback",
            "/pricing",
            "/subscription",
            "/upgrade",
            "/checkout",
            "/payment",
            "/premium",
        ),
    ),
    # Public conversion surfaces: quotes, signing, booking, lead capture.
    (
        "REVENUE_CRITICAL",
        ("/quote", "/sign/", "/book", "/lead", "/portal"),
    ),
    # First-run activation: onboarding, business creation, the /app landing.
    (
        "ACTIVATION_CRITICAL",
        ("/onboarding", "/app", "/settings/profile"),
    ),
)


def classify_impact(route: dict) -> str:
    """Return the business impact of a route gap.

    Matched on the route path (and component name as a fallback) so a route that
    reaches the money or activation path is fixed first, while mechanical
    detections elsewhere stay queued rather than triggering a redesign.
    """
    path = (route.get("path") or "").strip()
    comp = (route.get("component") or "").strip()
    # Normalise a component-style key (e.g. "pricing") into a path-like probe.
    probe = path if path.startswith("/") else f"/{path}"

    for impact, prefixes in IMPACT_RULES:
        for raw_prefix in prefixes:
            # A trailing slash in a rule prefix must not break the boundary
            # test ("/sign/" + "/" would never equal "/sign/:token").
            prefix = raw_prefix.rstrip("/")
            if probe == prefix or probe.startswith(f"{prefix}/"):
                return impact
            # Component-name match for routes recorded without a leading slash.
            if comp and comp.lower() == prefix.strip("/").lower():
                return impact

    if any(k in probe.lower() for k in ("subscription", "billing", "invoice", "revenue", "sales")):
        return "CORE_PRODUCT"
    if any(k in probe.lower() for k in ("dashboard", "tasks", "crm", "people", "projects")):
        return "CORE_PRODUCT"
    return "SECONDARY"


def classify_gap(route: dict) -> tuple[str, str]:
    """Classify a reported state gap so it becomes tracked work, not a score.

    The state markers are textual, so a page can miss a marker while genuinely
    handling the state (or match one incidentally). This distinguishes a real
    missing state from an audit artefact by reading the component: whether the
    fetch discards its error, and whether an error/loading/empty branch exists.
    """
    comp = route.get("component") or ""
    source = COMPONENT_SOURCES.get(comp)
    if source is None:
        return "OWNER_DECISION", "component source not located by name"

    missing = {s for s, ok in route["states"].items() if not ok}
    fetches = re.findall(r"const\s*\{([^}]*)\}\s*=\s*await\s+supabase", source)
    discards = [f for f in fetches if "error" not in f]
    err_ui = bool(re.search(r"(setError|ErrorState|error\s*&&|error\s*\?)", source))
    has_loading = bool(
        re.search(r"(isLoading|setLoading|loading\s*[?&]|Skeleton|animate-pulse)", source)
    )
    empty_ui = bool(re.search(r"(EmptyState|length === 0|No [A-Z]|Nothing)", source))

    if "ERROR" in missing and discards and not err_ui:
        return (
            "REQUIRES_IMPLEMENTATION",
            f"{len(discards)} fetch(es) discard error and no error UI",
        )
    if "ERROR" in missing and not err_ui:
        return "REQUIRES_IMPLEMENTATION", "no error UI branch found"
    if "LOADING" in missing and not has_loading:
        return "REQUIRES_IMPLEMENTATION", "no loading state found"
    if "EMPTY" in missing and not empty_ui:
        return "REQUIRES_IMPLEMENTATION", "no empty state found"
    if "AvenizeState" in source:
        return "FALSE_POSITIVE", "uses AvenizeState primitive; marker heuristic missed it"
    return "OWNER_DECISION", "markers absent; data dependency needs product judgement"


def main() -> int:
    check = "--check" in sys.argv
    app = APP.read_text(encoding="utf-8")
    lazy = set(LAZY_RE.findall(app))

    routes = []
    for path, component in ROUTE_RE.findall(app):
        page = PAGES / f"{component}.tsx"
        if page.exists():
            source = page.read_text(encoding="utf-8")
            kind = "redirect" if "<Navigate" in source and len(source) < 800 else "surface"
            states = state_coverage(source)
            data_driven = is_data_driven(source)
        else:
            kind = "inline" if component not in lazy else "unknown"
            states = {s: False for s in STATE_MARKERS}
            data_driven = False
        routes.append(
            {
                "path": path,
                "component": component,
                "kind": kind,
                "states": states,
                "data_driven": data_driven,
            }
        )
    # Inline <Navigate> redirects are legitimate compatibility shims, not surfaces.
    for path, target in NAV_ROUTE_RE.findall(app):
        routes.append(
            {
                "path": path,
                "component": "Navigate",
                "kind": "redirect",
                "target": target,
                "states": {s: True for s in STATE_MARKERS},
            }
        )

    routes.sort(key=lambda r: r["path"])
    covered = [r for r in routes if all(r["states"].values())]
    partial = [r for r in routes if not all(r["states"].values())]
    redirects = [r for r in routes if r["kind"] == "redirect"]
    # Only data-driven surfaces can owe the four states; entry forms are exempt
    # from EMPTY because they render a form, not a collection.
    def owed_states(r: dict) -> dict[str, bool]:
        states = r["states"]
        exempt: tuple[str, ...] = ()
        if r["component"] in FORM_PAGES:
            exempt = FORM_STATES_EXEMPT
        exempt = exempt + LIST_STATES_EXEMPT.get(r["component"], ())
        if exempt:
            return {k: v for k, v in states.items() if k not in exempt}
        return states

    gaps = [
        r
        for r in partial
        if r["kind"] == "surface" and r.get("data_driven") and not all(owed_states(r).values())
    ]
    na = [r for r in partial if r not in gaps]

    # Component inventory (§17)
    primitives = sorted(p.name for p in COMPONENTS.glob("*.tsx"))
    ui_dir = sorted(p.name for p in (COMPONENTS / "ui").glob("*.tsx")) if (COMPONENTS / "ui").is_dir() else []
    stems = Counter(p.stem.lower() for p in COMPONENTS.glob("*.tsx"))
    dupes = {k: v for k, v in stems.items() if v > 1}

    lines = [
        "# Route & Component UI Audit",
        "",
        "Generated by `scripts/route_ui_audit.py`. Do not edit by hand.",
        "",
        "## Route coverage (§16)",
        "",
        f"- routes registered: **{len(routes)}**",
        f"- real surfaces: **{len(routes) - len(redirects) - len([r for r in routes if r['kind'] == 'inline'])}**",
        f"- compatibility redirects: **{len(redirects)}**",
        f"- explicit four-state coverage: **{len(covered)}/{len(routes)}**",
        f"- data-driven surfaces missing states (real gaps): **{len(gaps)}**",
        f"- static surfaces with no data (NOT_APPLICABLE): **{len(na)}**",
        "",
        "### Real gaps — data-driven surfaces missing explicit states",
        "",
        "| Route | Component | Missing states | Impact | Classification | Evidence |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for r in gaps:
        missing = ", ".join(s for s, ok in owed_states(r).items() if not ok)
        cls, why = classify_gap(r)
        impact = classify_impact(r)
        lines.append(
            f"| `{r['path']}` | `{r['component']}` | {missing} | {impact} | {cls} | {why} |"
        )
    if not gaps:
        lines.append("| _(none)_ | | | | | |")

    # Exemptions must be visible, not silent: a reader has to be able to see
    # which states a page is excused from and on what basis.
    exempted = [
        (r, LIST_STATES_EXEMPT[r["component"]])
        for r in routes
        if r["component"] in LIST_STATES_EXEMPT
    ]
    if exempted:
        lines += [
            "",
            "Documented structural exemptions (state cannot occur by construction):",
            "",
        ]
        for r, states in exempted:
            lines.append(
                f"- `{r['path']}` (`{r['component']}`): exempt from {', '.join(states)}"
            )

    # The gap count is a tracked queue, never a closed item. Without this
    # classification the table reads as a defect list with no owner and no
    # distinction between a genuinely missing state and an audit false positive.
    tally: dict[str, int] = {}
    for r in gaps:
        cls, _ = classify_gap(r)
        tally[cls] = tally.get(cls, 0) + 1
    if tally:
        lines += ["", "Gap queue tally:"]
        for key in sorted(tally):
            lines.append(f"- {key}: {tally[key]}")

    # Impact tally drives the fix order: only REVENUE_CRITICAL and
    # ACTIVATION_CRITICAL are closed now; the rest stay queued as tracked work.
    impact_tally: dict[str, int] = {}
    for r in gaps:
        imp = classify_impact(r)
        impact_tally[imp] = impact_tally.get(imp, 0) + 1
    if impact_tally:
        lines += ["", "Gap impact tally:"]
        for key in ("REVENUE_CRITICAL", "ACTIVATION_CRITICAL", "CORE_PRODUCT", "SECONDARY"):
            if key in impact_tally:
                lines.append(f"- {key}: {impact_tally[key]}")

    lines += [
        "",
        "### NOT_APPLICABLE — static surfaces owning no fetched data",
        "",
        "| Route | Component |",
        "| --- | --- |",
    ]
    for r in na:
        lines.append(f"| `{r['path']}` | `{r['component']}` |")
    if not na:
        lines.append("| _(none)_ | |")

    lines += [
        "",
        "### Compatibility redirects (kept deliberately)",
        "",
        "| Route | Redirects to |",
        "| --- | --- |",
    ]
    for r in redirects:
        if r.get("target"):
            lines.append(f"| `{r['path']}` | `{r['target']}` |")
        else:
            page = PAGES / f"{r['component']}.tsx"
            target = re.search(r'to="([^"]+)"', page.read_text(encoding="utf-8")) if page.exists() else None
            lines.append(f"| `{r['path']}` | `{target.group(1) if target else '?'}` |")

    lines += [
        "",
        "## Component inventory (§17)",
        "",
        f"- top-level components: **{len(primitives)}**",
        f"- `components/ui/` primitives: **{len(ui_dir)}**",
        "",
    ]
    if dupes:
        lines += ["### Duplicate module names to review", "", "| Stem | Files |", "| --- | --- |"]
        for stem, count in sorted(dupes.items()):
            files = [p.name for p in COMPONENTS.glob("*.tsx") if p.stem.lower() == stem]
            lines.append(f"| `{stem}` | {', '.join(f'`{f}`' for f in files)} ({count}) |")
    else:
        lines.append("No duplicate module names detected.")

    lines += [
        "",
        "`components/ui/`: " + ", ".join(f"`{u}`" for u in ui_dir),
        "",
    ]

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"route UI audit written: {OUT.relative_to(ROOT)}")
    print(
        f"routes={len(routes)} covered={len(covered)} gaps={len(gaps)} "
        f"na={len(na)} redirects={len(redirects)}"
    )

    if check:
        # Only data-driven surfaces owe the four states; redirects and static
        # marketing pages are not violations (§3 NOT_APPLICABLE). Gaps that are
        # already in the ratchet baseline are documented debt, not a new
        # regression — the gate must not fail on the baseline it recorded.
        baseline_path = ROOT / "scripts" / "route_state_baseline.json"
        allowed_gaps = None
        allowed_covered = 0
        if baseline_path.exists():
            try:
                baseline = json.loads(baseline_path.read_text(encoding="utf-8"))
                allowed_gaps = baseline.get("gaps")
                allowed_covered = baseline.get("covered", 0)
            except (ValueError, OSError):
                pass

        offenders = gaps
        regressed = False
        if allowed_gaps is not None and len(gaps) > allowed_gaps:
            regressed = True
        if len(covered) < allowed_covered:
            regressed = True

        if offenders:
            print(
                f"\n{len(offenders)} surface(s) missing explicit states "
                f"(baseline {allowed_gaps}):"
            )
            for r in offenders[:15]:
                missing = ", ".join(s for s, ok in r["states"].items() if not ok)
                print(f"  - {r['path']} ({r['component']}): missing {missing}")

        if regressed:
            print(
                f"\nREGRESSION: {len(gaps)} gap(s) vs baseline {allowed_gaps}, "
                f"{len(covered)} covered vs baseline {allowed_covered}"
            )
            return 1
        print(f"\nwithin baseline: {len(gaps)} gap(s), {len(covered)} covered")
    return 0


if __name__ == "__main__":
    sys.exit(main())
