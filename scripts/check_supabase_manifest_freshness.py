#!/usr/bin/env python3
"""Fail when the committed supabase/constitution manifests are not the output
of scripts/generate_supabase_manifests.py.

Pure comparison: reads the tree, writes nothing, needs no database, no network
and no credentials. `supabase.manifests` used to verify only that the six
manifests exist and parse, so a hand-edited or stale manifest passed the gate
while its inputs had moved (issue #864).
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def stale_manifests(root: Path = ROOT) -> list[str]:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from generate_supabase_manifests import build_outputs

    stale = []
    for name, expected in build_outputs(root).items():
        target = root / "supabase" / "constitution" / name
        committed = target.read_text(encoding="utf-8") if target.exists() else ""
        if committed != expected:
            stale.append(name)
    return sorted(stale)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=str(ROOT), help="repository root to inspect")
    args = parser.parse_args(argv)
    root = Path(args.root).resolve()

    stale = stale_manifests(root)
    if stale:
        print("::error::supabase/constitution manifests are stale or hand-edited: "
              + ", ".join(stale))
        print("Run: python3 scripts/generate_supabase_manifests.py and commit the result.")
        return 1
    print("supabase/constitution manifests match generator output")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
