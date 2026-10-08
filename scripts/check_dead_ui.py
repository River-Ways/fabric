#!/usr/bin/env python3
"""Dead-UI gate: a control that does nothing must not look like an action.

The closeout standard is "no dead UI": every meaningful interaction must have a
consequence. A literal ``<button>`` with no handler is focusable and announced
to assistive technology as an action, but does nothing when pressed — the worst
form of dead UI, because it is indistinguishable from a working control.

This gate scans ``src/**/*.tsx`` for such controls and fails when a new one
appears. It is a ratchet, like the design-constitution gate: the known,
reviewed exceptions are listed below with the reason they are legitimate, and
anything else fails the build.

Usage:
    python3 scripts/check_dead_ui.py            # gate (exit 1 on new dead UI)
    python3 scripts/check_dead_ui.py --list     # print every finding
"""
from __future__ import annotations

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
SRC = ROOT / "src"

# Only the literal lowercase HTML element. The capitalized <Button> is a
# component that frequently receives its behaviour from a Radix ``asChild``
# trigger (PopoverTrigger, DialogTrigger), so flagging it is a false positive.
BUTTON = re.compile(r"<button\b([^>]*)>", re.S)

# Radix/shadcn primitives forward props to their own triggers; they legitimately
# carry no onClick of their own.
SKIP_DIRS = {"ui"}

# Reviewed exceptions: a control that intentionally has no onClick because its
# behaviour arrives another way. Each entry is path -> reason.
EXCEPTIONS: dict[str, str] = {
    "src/components/OrganismMotion.tsx": (
        "MotionButton spreads {...props}; the caller supplies onClick."
    ),
    "src/components/RepresentationEngine.tsx": (
        "deliberate onMouseDown (not onClick) so the menu closes before the "
        "select fires without losing the click target."
    ),
}


def has_handler(attrs: str) -> bool:
    if "onClick" in attrs:
        return True
    # A submit button is handled by the surrounding <form onSubmit>.
    if 'type="submit"' in attrs or "type='submit'" in attrs:
        return True
    # A disabled control is not dead UI: it visibly states it cannot be used.
    if "disabled" in attrs:
        return True
    return False


def scan() -> list[tuple[str, int, str]]:
    findings: list[tuple[str, int, str]] = []
    for path in sorted(SRC.rglob("*.tsx")):
        if path.parent.name in SKIP_DIRS:
            continue
        rel = path.relative_to(ROOT).as_posix()
        if rel in EXCEPTIONS:
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for match in BUTTON.finditer(text):
            if has_handler(match.group(1)):
                continue
            line = text[: match.start()].count("\n") + 1
            findings.append((rel, line, " ".join(match.group(0).split())[:100]))
    return findings


# A supabase-js TABLE builder RESOLVES with { data, error } — it does not throw
# on a database error. `await supabase.from(t).insert(...)` with the result
# discarded therefore cannot be caught and cannot be inspected: the write may
# have failed while the UI proceeds as though it succeeded. A control that
# appears to act and silently does not is the same class of defect as a
# handler-free button, so it is gated here.
#
# Deliberately narrow. `supabase.auth.*`, `storage.*` and `functions.invoke()`
# DO reject, and a mutation whose result is captured (`const { error } = ...`,
# `const res = ...`, `.throwOnError()`) is fine. Only a mutation builder whose
# entire result is thrown away is flagged.
MUTATION = re.compile(
    r"await\s+supabase\s*\n?\s*\.\s*from\([^)]*\)\s*\n?\s*\.\s*"
    r"(insert|update|upsert|delete)\s*\(",
    re.M,
)

# Reviewed exceptions: a mutation whose failure genuinely must not interrupt the
# user, and which is reported elsewhere or is not load-bearing. path -> reason.
MUTATION_EXCEPTIONS: dict[str, str] = {
    "src/lib/GamificationContext.tsx": (
        "Gamification is optional: the whole loader is wrapped in try/catch that "
        "falls back to zero XP, and a missing table must never block the app."
    ),
    "src/pages/Meetings.tsx": (
        "Participant notifications are a side channel; the meeting row is the "
        "load-bearing write and its error IS handled."
    ),
    "src/pages/CommentsAndTimeline.tsx": (
        "The timeline entry accompanies an already-persisted comment; the "
        "comment write and each attachment are handled individually."
    ),
}

# Historical debt, ratcheted like the design constitution: today's sites are
# recorded so the gate blocks GROWTH rather than failing on pre-existing code
# that has not been triaged yet. The count only burns down. Regenerate with
# --write-mutation-baseline after deliberately fixing or accepting sites.
MUTATION_BASELINE = pathlib.Path(__file__).with_name("dead_ui_mutation_baseline.json")


def scan_unchecked_mutation() -> list[tuple[str, int, str]]:
    findings: list[tuple[str, int, str]] = []
    for path in sorted(list(SRC.rglob("*.tsx")) + list(SRC.rglob("*.ts"))):
        if path.parent.name in SKIP_DIRS:
            continue
        rel = path.relative_to(ROOT).as_posix()
        if rel in MUTATION_EXCEPTIONS:
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for match in MUTATION.finditer(text):
            # Captured in any way (destructured or assigned) -> inspected or
            # intentionally forwarded; not this check's concern.
            preceding = text[max(0, match.start() - 80):match.start()]
            if re.search(r"(const|let|var)\s*(\{[^}]*\}|[A-Za-z_$][\w$]*)\s*=?\s*$", preceding):
                continue
            if re.search(r"\.\s*(throwOnError|select|single|maybeSingle)\s*\(", text[match.end():match.end() + 200]):
                continue
            line = text[:match.start()].count("\n") + 1
            findings.append((rel, line, match.group(1)))
    return findings


def _mutation_counts(findings: list[tuple[str, int, str]]) -> dict[str, int]:
    counts: dict[str, int] = {}
    for rel, _, _ in findings:
        counts[rel] = counts.get(rel, 0) + 1
    return counts


def check_unchecked_mutation(write: bool) -> list[tuple[str, int, str]]:
    """Return only findings that exceed the recorded baseline."""
    findings = scan_unchecked_mutation()
    counts = _mutation_counts(findings)

    if write:
        MUTATION_BASELINE.write_text(
            json.dumps({"counts": dict(sorted(counts.items()))}, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"wrote {MUTATION_BASELINE.name}: {len(counts)} file(s), {len(findings)} site(s)")
        return []

    if not MUTATION_BASELINE.exists():
        return findings

    baseline = json.loads(MUTATION_BASELINE.read_text(encoding="utf-8")).get("counts", {})
    out: list[tuple[str, int, str]] = []
    for rel, line, kind in findings:
        if counts.get(rel, 0) > baseline.get(rel, 0):
            out.append((rel, line, kind))
    return out


def main() -> int:
    findings = scan()
    if "--list" in sys.argv:
        for rel, line, snippet in findings:
            print(f"{rel}:{line}: {snippet}")

    unchecked = check_unchecked_mutation("--write-mutation-baseline" in sys.argv)
    if "--list" in sys.argv:
        for rel, line, kind in scan_unchecked_mutation():
            print(f"[unchecked-mutation] {rel}:{line}: {kind}")

    if unchecked:
        print(
            "FAIL: supabase mutation whose result is discarded entirely:",
            file=sys.stderr,
        )
        for rel, line, kind in unchecked:
            print(f"  {rel}:{line}: .{kind}()", file=sys.stderr)
        print(
            "\nA supabase table builder resolves with { data, error } and does "
            "not throw, so discarding the result means a failed write is "
            "indistinguishable from a successful one. Destructure `error` and "
            "report it. If the failure genuinely must not interrupt the user, "
            "add the file to MUTATION_EXCEPTIONS with the reason.",
            file=sys.stderr,
        )
        return 1

    if findings:
        print("FAIL: interactive control(s) with no handler:", file=sys.stderr)
        for rel, line, snippet in findings:
            print(f"  {rel}:{line}: {snippet}", file=sys.stderr)
        print(
            "\nWire each one to a real consequence, or render it as a "
            "non-interactive element (<span>) so it is not announced as an "
            "action. If a control is intentionally handler-free, add it to "
            "EXCEPTIONS in scripts/check_dead_ui.py with the reason.",
            file=sys.stderr,
        )
        return 1

    print(f"OK: no dead UI ({len(EXCEPTIONS)} reviewed exception(s) documented)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
