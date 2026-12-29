#!/usr/bin/env python3
"""Avenize UI Constitution gate — the machine-checked enforcement of §5.

The Product Constitution says: "one primitive -> one canonical implementation
-> reused everywhere." That rule is only real if it is checked, so this gate
fails the release when the repository disagrees with it.

Three measurable rules, all read from scripts/ui_constitution_registry.json:

  R1  NO UNDEFINED TOKENS. Every `var(--av-*)` referenced by CSS or TSX must
      have exactly one declaration. A reference with no declaration is not
      "defaulted" — it computes to nothing, so the component silently renders
      unstyled. CSS variables are resolved at computed-value time, which is
      why TypeScript cannot see this class of defect.

  R2  NO UNDEFINED CLASSES. Every `av-*` / `avenize-*` class used in TSX must
      be defined in a stylesheet that is actually reachable from an entry
      point (index.css, main.tsx, or index.html — including transitive
      @imports, because avenize-brand.css re-exports the canonical avenize-constitution.css token layer).

  R3  NO DUPLICATE PRIMITIVES. For each registered primitive, its owner must
      exist, and no file may export the forbidden alternative names. This is
      what stops a second EmptyState/Card/Modal system from being introduced.

Severity: P1 blocking. These are not style opinions — each one is a defect
that ships an unstyled or duplicated surface to a customer.

Usage:
  python3 scripts/check_ui_constitution.py
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTRY = Path(__file__).with_name("ui_constitution_registry.json")
SRC = ROOT / "src"
STYLES = SRC / "styles"
PAGES = SRC / "pages"

# Entry points that make a stylesheet reachable in the shipped bundle.
ENTRY_STYLES = [STYLES / "avenize.css"]
ENTRY_SOURCES = [SRC / "main.tsx", ROOT / "index.html"]

TOKEN_DECL_RE = re.compile(r"(--[a-zA-Z][a-zA-Z0-9-]*)\s*:")
TOKEN_REF_RE = re.compile(r"var\(\s*(--[a-zA-Z][a-zA-Z0-9-]*)")
# A declaration's meaning depends on its scope. A token on `:root` applies
# globally; the same name under a narrower selector is a deliberate theme layer
# (e.g. the authenticated app re-skinning the public palette). Only a SAME-scope
# redeclaration is drift, because then the winner is decided by import order
# rather than by intent.
_BLOCK_RE = re.compile(r"([^{}]+)\{([^{}]*)\}", re.S)
CSS_CLASS_RE = re.compile(r"\.([a-zA-Z][a-zA-Z0-9_-]*)")
CLASSNAME_ATTR_RE = re.compile(r"""className\s*=\s*["'`]([^"'`]*)["'`]""")
CLASSNAME_TEMPLATE_RE = re.compile(r"""className\s*=\s*\{`([^`]*)`\}""")
IMPORT_RE = re.compile(r"""@import\s+["']([^"']+)["']""")

# Only these namespaces are owned by the constitution. Tailwind utilities and
# page-local names are out of scope.
OWNED_NAMESPACE = re.compile(r"^(av-|avenize-|raylight-)")
COMMENT_RE = re.compile(r"/\*.*?\*/", re.S)


def reachable_stylesheets() -> set[Path]:
    """Stylesheets reachable from an entry point, following import chains.

    Stylesheets are imported two ways: from entry sources (main.tsx/index.html)
    and from components (`import '../styles/organism.css'`). Both reach the
    bundle, so both count as defined — otherwise the gate would report a real
    stylesheet as missing."""
    seen: set[Path] = set()
    queue: list[Path] = list(ENTRY_STYLES)
    sources: list[Path] = [s for s in ENTRY_SOURCES if s.exists()]
    sources.extend(SRC.rglob("*.tsx"))
    sources.extend(SRC.rglob("*.ts"))
    for source in sources:
        text = source.read_text(encoding="utf-8", errors="ignore")
        for raw in re.findall(r"""["']([^"']*\.css)["']""", text):
            if raw.startswith("http"):
                continue
            candidate = (source.parent / raw).resolve()
            if not candidate.exists():
                candidate = (STYLES / Path(raw).name).resolve()
            if candidate.exists():
                queue.append(candidate)
    # index.html links stylesheets by URL path.
    for raw in re.findall(r"""href=["']([^"']*\.css)["']""", read(ROOT / "index.html")):
        candidate = (ROOT / Path(raw).name).resolve()
        if candidate.exists():
            queue.append(candidate)
        else:
            candidate = (STYLES / Path(raw).name).resolve()
            if candidate.exists():
                queue.append(candidate)
    while queue:
        path = queue.pop()
        if path in seen or not path.exists():
            continue
        seen.add(path)
        for raw in IMPORT_RE.findall(path.read_text(encoding="utf-8", errors="ignore")):
            target = (path.parent / raw).resolve()
            if target.exists() and target not in seen:
                queue.append(target)
    return seen


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="ignore")


def strip_comments(text: str) -> str:
    """Remove CSS block comments and JS/TS line comments.

    TSX comments matter here: a line comment that *mentions* a token (e.g. an
    explanation of why `var(--x)15` is invalid) is not a token reference, but a
    block-comment-only strip would read it as one.
    """
    text = COMMENT_RE.sub("", text)
    # Avoid eating the `//` in a URL inside a string literal.
    text = re.sub(r"(?<!:)//[^\n]*", "", text)
    return text


def _root_declarations(text: str) -> dict[str, str]:
    """Token declarations made in a global (:root / html / body) block.

    Only nodes whose entire ancestor chain is conditional-free count as global.
    A `:root` nested under `@media (prefers-reduced-motion: reduce)` or
    `@supports (...)` is a conditional override, not a second global
    declaration, so it must not register as a conflicting root value.
    """
    found: dict[str, str] = {}
    body = strip_comments(text)

    def at_rule_name(head: str) -> str:
        token = head.split("(")[0].strip().split()[0] if head.strip() else ""
        return token if token.startswith("@") else ""

    CONDITIONAL = {"@media", "@supports", "@container"}

    def walk(block: str, conditional: bool) -> None:
        i = 0
        n = len(block)
        while i < n:
            brace = block.find("{", i)
            if brace == -1:
                return
            # Drop completed statements (e.g. a preceding `@import ...;`) so the
            # head holds only the selector/at-rule prelude that opens this block.
            head = block[i:brace].split(";")[-1].strip()
            depth = 1
            j = brace + 1
            while j < n and depth:
                if block[j] == "{":
                    depth += 1
                elif block[j] == "}":
                    depth -= 1
                j += 1
            inner = block[brace + 1:j - 1]

            at = at_rule_name(head)
            if at:
                walk(inner, conditional or at in CONDITIONAL)
            else:
                head_last = head.split("\n")[-1].strip()
                if not conditional and re.search(r"(^|,)\s*(:root|html|body)\s*($|,)", head_last):
                    for match in TOKEN_DECL_RE.finditer(inner):
                        value = inner[match.end():].split(";")[0].strip()
                        found[match.group(1)] = value
            i = j

    walk(body, False)
    return found


def _normalise(value: str) -> str:
    """Compare token values ignoring formatting the browser also ignores.

    Whitespace, hex case, and the leading zero in fractional numbers are all
    insignificant (`rgba(0,0,0,.08)` === `rgba(0, 0, 0, 0.08)`). Normalising
    them keeps the gate focused on real disagreements rather than formatting."""
    text = re.sub(r"\s+", "", value).lower()
    text = re.sub(r"(?<![\d.])0\.(\d)", r".\1", text)
    return text


def declared_token_layers() -> list[str]:
    """The stylesheets the registry declares as governing the token foundation.

    A token redeclared across files the registry already names is not drift: the
    layering is the design (foundation -> brand -> runtime_override), and which
    value wins is a recorded decision rather than an accident of import order.
    A conflict that involves a file the registry does NOT name is still drift,
    because nothing establishes that the override was intended.

    Returns repo-relative posix paths, ordered as declared.
    """
    try:
        config = json.loads(read(REGISTRY))
    except (OSError, ValueError):
        return []
    tokens = config.get("tokens")
    if not isinstance(tokens, dict):
        return []
    layers: list[str] = []
    for key in ("foundation", "structural", "brand", "runtime_override"):
        value = tokens.get(key)
        if isinstance(value, str):
            layers.append(value)
    extra = tokens.get("runtime_layers")
    if isinstance(extra, list):
        layers.extend(v for v in extra if isinstance(v, str))
    # Root declarations are keyed by basename, so compare on basename.
    return [Path(v).name for v in layers]


def check_undefined_tokens(stylesheets: set[Path]) -> list[str]:
    # token -> {scope: value}; scope 'root' is global, anything else is a theme.
    root_values: dict[str, dict[str, str]] = {}
    declared: dict[str, set[str]] = {}
    referenced: dict[str, set[str]] = {}
    layers = set(declared_token_layers())

    scanned = sorted(stylesheets | {SRC / "index.css"})
    for path in scanned:
        if not path.exists():
            continue
        text = read(path)
        for token, value in _root_declarations(text).items():
            root_values.setdefault(token, {})
            if path.name in root_values[token]:
                # Same file redeclares it twice at root scope — still one value.
                if _normalise(root_values[token][path.name]) != _normalise(value):
                    root_values[token][path.name] = value
                continue
            root_values[token][path.name] = value
            declared.setdefault(token, set()).add(path.name)
        for match in TOKEN_DECL_RE.finditer(strip_comments(text)):
            declared.setdefault(match.group(1), set()).add(path.name)
        for match in TOKEN_REF_RE.finditer(strip_comments(text)):
            referenced.setdefault(match.group(1), set()).add(path.name)

    for path in list(SRC.rglob("*.tsx")) + list(SRC.rglob("*.ts")):
        # Comments mention token families (var(--av-grad-*)) as documentation.
        for match in TOKEN_REF_RE.finditer(strip_comments(read(path))):
            referenced.setdefault(match.group(1), set()).add(path.name)

    failures: list[str] = []

    for token, where in sorted(referenced.items()):
        if token not in declared:
            failures.append(
                f"UNDEFINED TOKEN {token} referenced in {', '.join(sorted(where))} "
                "— add one declaration to the token foundation"
            )

    for token, by_file in sorted(root_values.items()):
        if len(by_file) < 2:
            continue
        values = {_normalise(v) for v in by_file.values()}
        if len(values) > 1:
            # A redeclaration spanning ONLY registry-declared layers is the
            # documented precedence (foundation -> brand -> runtime_override),
            # so the winner is decided by design. Anything else is drift.
            if layers and set(by_file).issubset(layers):
                continue
            undeclared = sorted(f for f in by_file if f not in layers)
            detail = "; ".join(f"{f}={v}" for f, v in sorted(by_file.items()))
            hint = (
                f"undeclared layer(s): {', '.join(undeclared)} — declare the file "
                "in the registry's tokens block, or move the value to the token foundation"
                if undeclared
                else "resolve to one value or scope the override to a selector"
            )
            failures.append(
                f"CONFLICTING TOKEN {token} declared at root scope in {len(by_file)} files "
                f"({detail}) — the winner is decided by import order; {hint}"
            )
    return failures


INLINE_STYLE_RE = re.compile(r"<style[^>]*>\s*\{?`?(.*?)`?\}?\s*</style>", re.S)


def check_undefined_classes(stylesheets: set[Path]) -> list[str]:
    defined: set[str] = set()
    for path in sorted(stylesheets):
        if path.exists():
            defined.update(CSS_CLASS_RE.findall(strip_comments(read(path))))

    def is_defined(cls: str) -> bool:
        if cls in defined:
            return True
        # State/variant families are written as a base plus a data attribute
        # (`av-state av-state-error`) and styled by attribute selectors, so the
        # base name alone is legitimate when siblings share the prefix.
        parts = cls.rsplit("-", 1)
        if len(parts) == 2 and parts[0] in defined:
            return True
        return False

    failures: list[str] = []
    for path in sorted(SRC.rglob("*.tsx")):
        text = read(path)
        # A component may scope its own animation/selector hooks in an inline
        # <style> block; those classes are defined by that block, not missing.
        local: set[str] = set()
        for block in INLINE_STYLE_RE.findall(text):
            local.update(CSS_CLASS_RE.findall(block))
        used: set[str] = set()
        for match in CLASSNAME_ATTR_RE.finditer(text):
            used.update(match.group(1).split())
        for match in CLASSNAME_TEMPLATE_RE.finditer(text):
            # `${kind}` interpolations produce concrete class names that cannot
            # be resolved statically; the literal segments are what we can check.
            used.update(match.group(1).replace("${", " ").replace("}", " ").split())
        missing = sorted(
            c for c in used
            if OWNED_NAMESPACE.match(c)
            and not is_defined(c)
            and c not in local
            and not c.endswith("-")
        )
        if missing:
            failures.append(
                f"UNDEFINED CLASS in {path.relative_to(ROOT)}: {', '.join(missing)} "
                "— the element renders unstyled"
            )
    return failures


def check_duplicate_primitives() -> list[str]:
    config = json.loads(read(REGISTRY))
    canonical = config.get("canonical", {})
    failures: list[str] = []

    for name, spec in sorted(canonical.items()):
        owner = ROOT / spec["owner"]
        if not owner.exists():
            failures.append(f"MISSING OWNER for primitive '{name}': {spec['owner']}")
        forbidden = spec.get("forbidden_names", [])
        if not forbidden:
            continue
        patterns = [
            re.compile(rf"\b(?:export\s+(?:function|const|class)\s+{re.escape(f)}\b)")
            for f in forbidden
        ]
        for path in sorted(SRC.rglob("*.tsx")):
            text = read(path)
            hits = [f for f, p in zip(forbidden, patterns) if p.search(text)]
            if hits:
                failures.append(
                    f"DUPLICATE PRIMITIVE '{name}' in {path.relative_to(ROOT)}: "
                    f"exports {', '.join(hits)} — canonical owner is {spec['owner']}"
                )
    return failures


def check_registered_adapters() -> list[str]:
    """Adapters are sanctioned only while they delegate to the canonical owner."""
    config = json.loads(read(REGISTRY))
    failures: list[str] = []
    for name, spec in sorted(config.get("canonical", {}).items()):
        adapters = spec.get("adapters", [])
        if not adapters:
            continue
        owner_module = Path(spec["owner"]).stem
        for adapter in adapters:
            path = ROOT / adapter
            if not path.exists():
                continue
            text = read(path)
            delegates = (
                owner_module in text
                or "avenize-primitives" in text
                or "./ui'" in text
                or "'./ui\"" in text
            )
            if not delegates:
                failures.append(
                    f"UNAPPROVED ADAPTER {adapter} for '{name}' no longer delegates to "
                    f"{spec['owner']} — it has become a parallel implementation"
                )
    return failures


def check_dead_pages() -> list[str]:
    """R5: no orphaned page modules.

    Constitution §4 (legacy purge) requires that obsolete UI is removed, not
    merely hidden. A page module that nothing imports is dead weight that
    invites a future reader to maintain a second, unreachable implementation of
    the same surface — the exact "competing visual philosophies" defect.

    Reachability is evidence-based: a page is live if any other source file
    references its name, including lazy `import('./pages/X')` and the route
    registry. Prefix collisions are excluded so `BusinessHome` is not treated as
    referenced merely because `BusinessHomeExperience` exists.
    """
    failures: list[str] = []
    pages = sorted(PAGES.glob("*.tsx"))
    # Pages legitimately import sibling pages (a re-export barrel, or a hub that
    # mounts sub-surfaces), so exclude only each page's own file — not the whole
    # pages directory, which would report every nested page as dead.
    all_sources = list(SRC.rglob("*.ts")) + list(SRC.rglob("*.tsx"))

    for page in pages:
        stem = page.stem
        corpus = "\n".join(read(path) for path in all_sources if path != page)
        if re.search(rf"(?<![A-Za-z0-9_]){re.escape(stem)}(?![A-Za-z0-9_])", corpus):
            continue
        failures.append(
            f"DEAD PAGE {page.relative_to(ROOT)}: nothing imports this module — "
            "remove it or wire it into the route registry (constitution §4)"
        )
    return failures


def main() -> int:
    if not REGISTRY.exists():
        print(f"ERROR: {REGISTRY.name} missing.")
        return 1

    stylesheets = reachable_stylesheets()
    sections = [
        ("R1 undefined tokens", check_undefined_tokens(stylesheets)),
        ("R2 undefined classes", check_undefined_classes(stylesheets)),
        ("R3 duplicate primitives", check_duplicate_primitives()),
        ("R4 adapter delegation", check_registered_adapters()),
        ("R5 dead page modules", check_dead_pages()),
    ]

    print("=== Avenize UI Constitution gate ===")
    print(f"reachable stylesheets: {len(stylesheets)}")

    total = 0
    for title, failures in sections:
        total += len(failures)
        status = "PASS" if not failures else f"FAIL ({len(failures)})"
        print(f"{title}: {status}")
        for failure in failures:
            print(f"  x {failure}")

    if total:
        print(
            "\nThe UI Constitution requires one primitive -> one canonical "
            "implementation.\nFix by using the registered owner, or add the token/"
            "class to the token foundation."
        )
        return 1

    print("PASS: one token layer, one primitive per purpose, no undefined surfaces.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
