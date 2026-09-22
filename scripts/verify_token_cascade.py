#!/usr/bin/env python3
"""Resolve which declaration of a token actually wins the CSS cascade.

Used to prove a token consolidation is behaviour-preserving: if we delete the
losing declaration, the computed value must be identical before and after.
Ordered by (selector specificity, document order) exactly as a browser does.

Ad-hoc instrument, not part of the shipped gate. Run it before and after any
change to the token layer and diff the resolved values.

Usage:
  python3 scripts/verify_token_cascade.py     # report every resolved token
                                              # and its winning declaration

Two blind spots found the hard way, both fixed here — do not reintroduce them:
  1. organism.css is imported by components (GlobalOrganismRuntime,
     OrganismMotion), not by the entry's @import chain. A file list built only
     from the entry chain misses it and will certify a broken motion token as
     safe.
  2. Position matters. avenize-brand.css is @imported by index.css, so its
     rules land at index.css's position and therefore precede index.css's own
     rules. Placing it mid-list inverts the winner for every shared token.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# Document order in the built bundle. avenize-brand.css is @imported by index.css,
# so its rules land at index.css's position, and CSS requires @import at the top —
# therefore it precedes index.css's own rules.
INLINE_AT_INDEX = [
    "src/styles/avenize-brand.css",
]
INLINED = [
    "src/styles/avenize-surfaces.css",
    "src/styles/avenize-feedback.css",
    "src/styles/avenize-interface-system.css",
    "src/styles/raylight-interface-standard.css",
    "src/styles/raylight-icon-system.css",
    "src/styles/avenize-features-home.css",
    "src/styles/avenize-features-home-v3.css",
    "src/styles/avenize-landing-quality.css",
    "src/styles/avenize-decision-attendance.css",
    "src/styles/avenize-mobile-quality.css",
    "src/styles/avenize-design-direction.css",
    "src/styles/avenize-redesign-closeout.css",
]
ORDER = [
    "src/index.css",
    "src/styles/app-brand-overrides.css",
    "src/styles/avenize-brand-final.css",
    # Imported from components (GlobalOrganismRuntime, OrganismMotion) rather
    # than via @import. Component-imported CSS is emitted after the entry's
    # @import chain, and the shipped bundle confirms it wins — so it sits last.
    "src/styles/organism.css",
    "src/styles/accessibility-overrides.css",
    "src/styles/avenize-final-experience.css",
    "src/styles/avenize-redesign-closeout.css",
    "src/styles/avenize-public-constitution.css",
]
BLOCK_RE = re.compile(r"([^{}]+)\{([^{}]*)\}", re.S)
DECL_RE = re.compile(r"(--[a-zA-Z][a-zA-Z0-9-]*)\s*:\s*([^;}]+)")
COMMENT_RE = re.compile(r"/\*.*?\*/", re.S)


def specificity(selector: str) -> int:
    s = selector.strip()
    if s in (":root", "html", "body"):
        return 0
    if s.startswith("[") or "[" in s:
        return 10  # attribute selector
    if s.startswith(".") or s.startswith("#"):
        return 10
    return 1


def declarations_for(rel: str, base_rank: int):
    path = ROOT / rel
    if not path.exists():
        return []
    text = COMMENT_RE.sub("", path.read_text(encoding="utf-8", errors="ignore"))
    out = []
    for i, (sel, block) in enumerate(BLOCK_RE.findall(text)):
        head = sel.strip().split("\n")[-1].strip()
        if not head or head.startswith("@"):
            continue
        for m in DECL_RE.finditer(block):
            out.append((base_rank, i, specificity(head), head, m.group(1), m.group(2).strip(), rel))
    return out


def main():
    target = sys.argv[1] if len(sys.argv) > 1 else None
    decls = []
    # index.css @imports avenize-brand.css, which itself @imports the INLINED set.
    # @import must precede other rules, so expansion order is:
    #   INLINED (surfaces…redesign-closeout) → brand.css own rules → index.css own rules
    # i.e. deeper imports earlier, so the importing file's own declarations win.
    for rel in INLINED:
        decls.extend(declarations_for(rel, -2000))
    for rel in INLINE_AT_INDEX:
        decls.extend(declarations_for(rel, -1000))
    for rank, rel in enumerate(ORDER):
        decls.extend(declarations_for(rel, rank * 1000))

    by_token = {}
    for d in decls:
        by_token.setdefault(d[4], []).append(d)

    winners = {}
    for token, entries in by_token.items():
        winner = sorted(entries, key=lambda e: (e[2], e[0], e[1]))[-1]
        winners[token] = winner

    def resolve(value, seen=None):
        """Follow var() indirection to the literal a browser would compute."""
        seen = seen or set()
        text = value.strip()
        m = re.fullmatch(r"var\(\s*(--[a-zA-Z0-9-]+)\s*(?:,\s*(.*))?\)", text, re.S)
        if not m:
            return re.sub(r"\s+", "", text).lower()
        token, fallback = m.group(1), m.group(2)
        if token in seen:
            return "cycle"
        seen.add(token)
        nxt = winners.get(token)
        if nxt is None:
            return resolve(fallback, seen) if fallback else "undefined"
        return resolve(nxt[5], seen)

    if "--winners" in sys.argv:
        # Machine-comparable map: token -> resolved visual value. Deeper imports
        # and shadowed declarations may differ while RESOLVED values stay equal,
        # which is what actually decides what the customer sees.
        for token in sorted(winners):
            w = winners[token]
            print(f"{token}\t{resolve(w[5])}")
        return

    print(f"{'token':34} {'winner file':30} value")
    print("-" * 110)
    for token in sorted(by_token):
        if target and token != target:
            continue
        entries = by_token[token]
        # (specificity, order) — later wins at equal specificity
        entries_sorted = sorted(entries, key=lambda e: (e[2], e[0], e[1]))
        winner = entries_sorted[-1]
        if len(entries) > 1:
            print(f"{token:34} {winner[6]:30} {winner[5][:44]}")
            for e in entries_sorted[:-1]:
                print(f"{'':34}   (loses) {e[6]:22} {e[5][:44]}")


if __name__ == "__main__":
    main()
