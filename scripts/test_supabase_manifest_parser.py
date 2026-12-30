#!/usr/bin/env python3
"""Regression tests for quoted and dropped RLS policy manifest parsing."""
from __future__ import annotations

import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from scripts import generate_supabase_manifests as generator


def main() -> int:
    original_migrations = generator.MIGRATIONS
    try:
        with tempfile.TemporaryDirectory(prefix="avenize-policy-parser-") as temp:
            migrations = Path(temp)
            (migrations / "001_create.sql").write_text(
                'CREATE POLICY "Admins can view business analytics" ON public.analytics_events FOR SELECT USING (true);\n'
                'CREATE POLICY analytics_member_read ON public.analytics_events FOR SELECT USING (true);\n',
                encoding="utf-8",
            )
            (migrations / "002_replace.sql").write_text(
                'DROP POLICY IF EXISTS "Admins can view business analytics" ON public.analytics_events;\n'
                'CREATE POLICY "Active admins can view all analytics" ON "public".analytics_events FOR SELECT USING (true);\n',
                encoding="utf-8",
            )
            (migrations / "003_remove.sql").write_text(
                'DROP POLICY analytics_member_read ON analytics_events;\n',
                encoding="utf-8",
            )

            generator.MIGRATIONS = migrations
            policies = generator.scan_migration_patterns()["policies"]
            active = {(item["table"], item["policy"]): item["defined_in"] for item in policies}

            assert ("analytics_events", "Admins can view business analytics") not in active
            assert ("analytics_events", "analytics_member_read") not in active
            assert active.get(("analytics_events", "Active admins can view all analytics")) == "002_replace.sql"
            print("PASS: quoted policy names and ordered CREATE/DROP events are represented accurately.")
            return 0
    finally:
        generator.MIGRATIONS = original_migrations


if __name__ == "__main__":
    raise SystemExit(main())
