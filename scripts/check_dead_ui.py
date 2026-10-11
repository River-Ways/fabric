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

The sibling defect — a write whose result is discarded, so a failed mutation
looks like a successful one — is gated separately by
``scripts/check_unchecked_mutations.mjs``, which parses the code rather than
matching patterns (a regex cannot reliably tell a captured ternary from a
discarded ``await``).

Usage:
    python3 scripts/check_dead_ui.py            # gate (exit 1 on new dead UI)
    python3 scripts/check_dead_ui.py --list     # print every finding
"""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
SRC = ROOT / "src"

# Only the literal lowercase HTML element. The capitalized <Button> is a
# component that frequently receives its behaviour from a Radix ``asChild``
# trigger (PopoverTrigger, DialogTrigger), so flagging it is a false positive.
BUTTON_START = re.compile(r"<button\b")


def _read_attrs(text: str, start: int) -> str:
    """Return the attribute text between ``<button`` and its closing ``>``.

    Tracks JSX brace depth and string quotes so a ``>`` inside an expression
    (e.g. ``onClick={() => …}`` or ``ref={(n) => …}``) does not terminate the
    tag early — a naive ``[^>]*`` does, which produced false positives on
    perfectly handled buttons.
    """
    i = start
    depth = 0
    quote: str | None = None
    out: list[str] = []
    while i < len(text):
        ch = text[i]
        if quote:
            if ch == quote:
                quote = None
            out.append(ch)
        elif ch in "\"'`":
            quote = ch
            out.append(ch)
        elif ch == "{":
            depth += 1
            out.append(ch)
        elif ch == "}":
            depth = max(0, depth - 1)
            out.append(ch)
        elif ch == ">" and depth == 0:
            break
        else:
            out.append(ch)
        i += 1
    return "".join(out)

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
        for match in BUTTON_START.finditer(text):
            attrs = _read_attrs(text, match.end())
            if has_handler(attrs):
                continue
            line = text[: match.start()].count("\n") + 1
            findings.append((rel, line, " ".join(f"<button{attrs}>".split())[:100]))
    return findings


def main() -> int:
    findings = scan()
    if "--list" in sys.argv:
        for rel, line, snippet in findings:
            print(f"{rel}:{line}: {snippet}")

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
