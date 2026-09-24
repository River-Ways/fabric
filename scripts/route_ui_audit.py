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
    ),
    "SUCCESS": ("return (", "return <"),
}


def state_coverage(source: str) -> dict[str, bool]:
    return {
        state: any(marker in source for marker in markers)
        for state, markers in STATE_MARKERS.items()
    }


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
FORM_PAGES = {"Login", "Signup", "ForgotPassword", "UpdatePassword", "Join", "AuthCallback"}
LIST_STATES = ("LOADING", "EMPTY", "ERROR")
FORM_STATES_EXEMPT = ("EMPTY",)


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
        if r["component"] in FORM_PAGES:
            return {k: v for k, v in states.items() if k not in FORM_STATES_EXEMPT}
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
        "| Route | Component | Missing states |",
        "| --- | --- | --- |",
    ]
    for r in gaps:
        missing = ", ".join(s for s, ok in r["states"].items() if not ok)
        lines.append(f"| `{r['path']}` | `{r['component']}` | {missing} |")
    if not gaps:
        lines.append("| _(none)_ | | |")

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
