#!/usr/bin/env python3
"""Generate the Avenize connected wordmark (Direction C — Fully Connected).

The artwork is a single continuous monoline path plus the dot of the "i".
Every letter is joined to the next: where a glyph would otherwise be entered at
an awkward height, the pen retraces an existing stroke, which is invisible at a
uniform stroke weight.

Metrics
  x-height 100 units, baseline at y=110, stroke 13, viewBox -18 -42 564 188.
  Local y: 0 = x-height top, 100 = baseline.

Progressive motion
  A -2.5deg forward skew and a terminal that resolves forward and upward at the
  end of the word.

Run with --write to regenerate src/components/AvenizeWordmark.tsx and the
public logo/favicon assets. The generated output is committed; this script
exists so the construction is reviewable and reproducible.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

TOP = 10.0
STROKE = 13.0
SKEW = -2.5
BASELINE_Y = 110.0
RX, RY, BAR_Y = 34, 45, 47
A50X = RX + 34 * math.cos(math.radians(50))
A50Y = BAR_Y + RY * math.sin(math.radians(50))


def y(local: float) -> float:
    return TOP + local


def n(v: float) -> str:
    return f"{v:.2f}".rstrip("0").rstrip(".")


class Pen:
    def __init__(self) -> None:
        self.parts: list[str] = []

    def move(self, x: float, ly: float) -> None:
        self.parts.append(f"M {n(x)} {n(y(ly))}")

    def line(self, x: float, ly: float) -> None:
        self.parts.append(f"L {n(x)} {n(y(ly))}")

    def curve(self, x1: float, y1: float, x2: float, y2: float, x: float, ly: float) -> None:
        self.parts.append(
            f"C {n(x1)} {n(y(y1))} {n(x2)} {n(y(y2))} {n(x)} {n(y(ly))}"
        )

    def arc(self, rx: float, ry: float, large: int, sweep: int, x: float, ly: float) -> None:
        self.parts.append(f"A {n(rx)} {n(ry)} 0 {large} {sweep} {n(x)} {n(y(ly))}")

    def d(self) -> str:
        return " ".join(self.parts)


def e_glyph(pen: Pen, x: float, tail: bool = False) -> None:
    """Crossbar first, then the bowl the long way round, so the pen EXITS at the
    lower-right aperture. Exiting there is what lets the next letter join
    without a subpath starting inside the bowl."""
    pen.move(x + 10, BAR_Y)
    pen.line(x + 68, BAR_Y)
    pen.arc(RX, RY, 1, 0, x + A50X, A50Y)
    if tail:
        pen.curve(x + 40, 98, x + 54, 96, x + 66, 86)


def build() -> tuple[str, float, float]:
    pen = Pen()
    x = 6.0

    # a — ellipse bowl + stem
    pen.move(x, 64)
    pen.arc(34, 36, 1, 1, x + 68, 64)
    pen.arc(34, 36, 1, 1, x, 64)
    pen.move(x + 68, 28)
    pen.line(x + 68, 100)
    x += 68

    # a → v (baseline bridge)
    pen.move(x - 1, 100)
    pen.curve(x + 6, 104, x + 16, 104, x + 24, 100)
    x += 24

    # v — entered at the bottom vertex; the retrace is invisible
    pen.move(x + 27, 100)
    pen.line(x, 10)
    pen.line(x + 27, 100)
    pen.line(x + 54, 10)
    x += 54

    # v → e
    pen.move(x, 10)
    pen.curve(x + 4, 22, x + 8, 38, x + 14, BAR_Y)
    x += 14

    e_glyph(pen, x)
    x += 68

    # e → n
    pen.move(x, 82)
    pen.curve(x + 8, 74, x + 14, 48, x + 18, 38)
    x += 18

    # n
    pen.move(x, 100)
    pen.line(x, 38)
    pen.arc(29, 29, 0, 1, x + 58, 38)
    pen.line(x + 58, 100)
    x += 58

    # n → i
    pen.move(x, 100)
    pen.curve(x + 7, 94, x + 13, 48, x + 20, 10)
    x += 20

    # i
    pen.move(x, 10)
    pen.line(x, 100)
    dot = (x + 1.0, -17)
    x += 8

    # i → z
    pen.move(x - 1, 100)
    pen.curve(x + 5, 104, x + 14, 104, x + 22, 100)
    x += 22

    # z
    pen.move(x, 10)
    pen.line(x + 56, 10)
    pen.line(x + 4, 100)
    pen.line(x + 60, 100)
    x += 60

    # z → final e
    pen.move(x, 100)
    pen.curve(x + 4, 92, x + 8, 66, x + 12, BAR_Y)
    x += 12

    e_glyph(pen, x, tail=True)
    end = x + 66

    return pen.d(), end, dot[0]


def svg_document(stroke: str = "currentColor", width: int | None = None) -> str:
    d, end, dot_x = build()
    view_w = end + 36
    size = f' width="{width}"' if width else ""
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="-18 -42 {n(view_w)} 188"'
        f'{size} role="img" aria-label="avenize"><title>avenize</title>\n'
        f'<g transform="skewX({SKEW})" fill="none" stroke="{stroke}" stroke-width="{n(STROKE)}"'
        f' stroke-linecap="round" stroke-linejoin="round">\n'
        f'<path d="{d}"/>\n'
        f'<circle cx="{n(dot_x)}" cy="{n(y(-17))}" r="{n(STROKE / 2 + 1.1)}" fill="{stroke}" stroke="none"/>\n'
        f"</g></svg>"
    )


def favicon_document() -> str:
    """The favicon is the wordmark itself — no separate symbol."""
    d, end, dot_x = build()
    word_w = end + 18
    scale = 452 / word_w
    tx = (512 - word_w * scale) / 2
    ty = (512 - 188 * scale) / 2 - (-42) * scale
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" role="img" aria-label="avenize">\n'
        "<title>avenize</title>\n"
        '<rect width="512" height="512" rx="112" fill="#08070C"/>\n'
        f'<g transform="translate({n(tx)} {n(ty)}) scale({n(scale)}) skewX({SKEW})" fill="none"'
        f' stroke="#F6F5F1" stroke-width="{n(STROKE)}" stroke-linecap="round" stroke-linejoin="round">\n'
        f'<path d="{d}"/>\n'
        f'<circle cx="{n(dot_x)}" cy="{n(y(-17))}" r="{n(STROKE / 2 + 1.1)}" fill="#F6F5F1" stroke="none"/>\n'
        "</g></svg>"
    )


def main() -> int:
    if "--write" not in sys.argv:
        print(svg_document())
        return 0

    root = Path(__file__).resolve().parent.parent
    d, end, dot_x = build()

    (root / "public/logo.svg").write_text(svg_document("#08070C"), encoding="utf-8")
    (root / "public/logo-inverse.svg").write_text(svg_document("#F6F5F1"), encoding="utf-8")
    (root / "public/favicon.svg").write_text(favicon_document(), encoding="utf-8")
    print("wrote public/logo.svg, public/logo-inverse.svg, public/favicon.svg")
    print(f"wordmark width {end:.0f} units, {len(d)} path chars")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
