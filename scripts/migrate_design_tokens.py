#!/usr/bin/env python3
"""One-time source codemod for Avenize Design Constitution v2.

This script is intentionally deterministic and scoped to rendered UI source.
It preserves arbitrary numeric layout values by promoting them to semantic CSS
variables instead of changing geometry, and maps legacy color utilities to the
approved Avenize semantic token layer.
"""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_DIRS = [ROOT / "src/pages", ROOT / "src/components"]
TOKEN_FILE = ROOT / "src/styles/avenize-brand.css"
EXTENSIONS = {".tsx", ".jsx", ".ts", ".js"}

COLOR_FAMILY = {
    "blue": "primary",
    "indigo": "primary",
    "violet": "primary",
    "purple": "primary",
    "green": "success",
    "emerald": "success",
    "red": "danger",
    "rose": "danger",
    "yellow": "warning",
    "amber": "warning",
    "orange": "warning",
}

FORBIDDEN = re.compile(
    r"(?P<prefix>from|via|to|bg|text|border|ring|decoration|outline|shadow)-"
    r"(?P<family>blue|indigo|violet|purple|green|emerald|red|rose|yellow|amber|orange)-(?P<shade>\d{2,3})\b"
)
ARBITRARY_LAYOUT = re.compile(
    r"(?P<prefix>(?:m|mt|mr|mb|ml|mx|my|p|pt|pr|pb|pl|px|py|gap|space-[xy]|w|h|top|right|bottom|left|rounded))-\[(?P<value>\d+(?:\.\d+)?(?:px|rem|em))\]"
)
HEX_CLASS = re.compile(
    r"(?P<prefix>(?:bg|text|border|ring|decoration|outline|from|via|to)-)\[#(?P<hex>[0-9a-fA-F]{3,8})\]"
)


def semantic(prefix: str, family: str, shade: str) -> str:
    role = COLOR_FAMILY[family]
    soft = shade in {"50", "100", "200"}
    if prefix == "text":
        token = {
            "primary": "av-text",
            "success": "av-success",
            "danger": "av-danger",
            "warning": "av-warning",
        }[role]
    elif prefix == "border":
        token = "av-border-strong" if not soft else "av-border"
    elif prefix in {"from", "via", "to"}:
        token = {
            "primary": "av-primary",
            "success": "av-success",
            "danger": "av-danger",
            "warning": "av-warning",
        }[role]
    else:
        token = {
            "primary": "av-primary-soft" if soft else "av-primary",
            "success": "av-success-soft" if soft else "av-success",
            "danger": "av-danger-soft" if soft else "av-danger",
            "warning": "av-warning-soft" if soft else "av-warning",
        }[role]
    return f"{prefix}-[var(--{token})]"


def replace_colors(text: str) -> str:
    return FORBIDDEN.sub(lambda m: semantic(m.group("prefix"), m.group("family"), m.group("shade")), text)


def replace_hex_classes(text: str) -> str:
    def repl(match: re.Match[str]) -> str:
        prefix = match.group("prefix")[:-1]
        if prefix == "text":
            token = "--av-text"
        elif prefix == "border":
            token = "--av-border"
        elif prefix in {"from", "via", "to"}:
            token = "--av-primary"
        else:
            token = "--av-surface-2"
        return f"{prefix}-[var({token})]"
    return HEX_CLASS.sub(repl, text)


def promote_layout_tokens(text: str, values: set[str]) -> str:
    def repl(match: re.Match[str]) -> str:
        value = match.group("value")
        safe = value.replace(".", "_")
        values.add(value)
        return f"{match.group('prefix')}-[var(--av-layout-{safe})]"
    return ARBITRARY_LAYOUT.sub(repl, text)


def replace_inline_colors(text: str) -> str:
    # Inline style declarations are rare but are part of the same visual contract.
    prop_token = {
        "color": "--av-text",
        "backgroundColor": "--av-surface",
        "borderColor": "--av-border",
        "fill": "--av-text",
        "stroke": "--av-text",
        "outlineColor": "--av-border",
        "boxShadow": "--av-shadow-sm",
    }
    for prop, token in prop_token.items():
        pattern = re.compile(
            rf"({re.escape(prop)}\s*:\s*)(?:['\"])?(?:#[0-9a-fA-F]{{3,8}}|(?:rgb|rgba|hsl|hsla)\([^)]*\))(?:['\"])?"
        )
        text = pattern.sub(rf"\1'var({token})'", text)
    return text


def files():
    for directory in SRC_DIRS:
        if directory.exists():
            yield from (p for p in directory.rglob("*") if p.is_file() and p.suffix in EXTENSIONS)


def update_tokens(values: set[str]) -> bool:
    if not values or not TOKEN_FILE.exists():
        return False
    text = TOKEN_FILE.read_text(encoding="utf-8")
    marker = "  /* Constitution v2: promoted legacy numeric layout values. */\n"
    if marker in text:
        return False
    lines = [marker]
    for value in sorted(values, key=lambda v: (len(v), v)):
        safe = value.replace(".", "_")
        lines.append(f"  --av-layout-{safe}: {value};\n")
    insert = "\n".join(lines)
    anchor = ":root {\n"
    if anchor not in text:
        return False
    text = text.replace(anchor, anchor + insert, 1)
    TOKEN_FILE.write_text(text, encoding="utf-8")
    return True


def main() -> None:
    values: set[str] = set()
    changed = []
    for path in files():
        original = path.read_text(encoding="utf-8", errors="ignore")
        updated = original
        updated = replace_colors(updated)
        updated = replace_hex_classes(updated)
        updated = promote_layout_tokens(updated, values)
        updated = replace_inline_colors(updated)
        if updated != original:
            path.write_text(updated, encoding="utf-8")
            changed.append(path.relative_to(ROOT).as_posix())
    token_changed = update_tokens(values)
    print(f"design-codemod: changed {len(changed)} source files; promoted {len(values)} layout values; token-file-updated={token_changed}")
    for path in changed:
        print(path)


if __name__ == "__main__":
    main()
