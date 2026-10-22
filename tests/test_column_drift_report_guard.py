"""The column-drift report is a committed input to the convergence planner.

`verify_production_columns.py` writes `supabase/contract/column_drift_report.json`
by default, and `scripts/plan_migration_convergence.py` reads it to decide which
repair migrations go into the reviewed apply set. A probe that reached nothing
(bad key, 401/403, rate limit, timeout, truncation) reports `ok=0, drift=0,
unknown=all` — which reads as "no drift" and would silently SHRINK the plan.

These tests pin the guard: an inconclusive probe must not overwrite the tracked
file unless the caller explicitly opts in.
"""
from __future__ import annotations

import importlib.util
import io
import json
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def _load():
    spec = importlib.util.spec_from_file_location(
        "verify_production_columns", ROOT / "scripts" / "verify_production_columns.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ColumnDriftGuardTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.module = _load()

    def _run(self, out_path, allow_inconclusive, monkeypatch_probe):
        """Drive main() with the network probe stubbed out."""
        module = self.module
        original = module.probe_column
        module.probe_column = monkeypatch_probe
        argv = ["verify_production_columns.py", "--json", str(out_path), "--limit", "3"]
        if allow_inconclusive:
            argv.append("--allow-inconclusive")
        import os
        old_url, old_key = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_KEY")
        old_argv = module.sys.argv
        os.environ["SUPABASE_URL"] = "https://example.invalid"
        os.environ["SUPABASE_KEY"] = "test-key"
        module.sys.argv = argv
        try:
            with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
                return module.main()
        finally:
            module.probe_column = original
            module.sys.argv = old_argv
            if old_url is None:
                os.environ.pop("SUPABASE_URL", None)
            else:
                os.environ["SUPABASE_URL"] = old_url
            if old_key is None:
                os.environ.pop("SUPABASE_KEY", None)
            else:
                os.environ["SUPABASE_KEY"] = old_key

    def test_inconclusive_probe_refuses_to_overwrite_a_tracked_input(self):
        """All-unknown must not be written over a real report."""
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "column_drift_report.json"
            sentinel = {"target": "x", "summary": {"probed": 600, "ok": 0, "drift": 16, "unknown": 584},
                        "column_drift": [{"table": "t", "column": "c"}]}
            target.write_text(json.dumps(sentinel))
            before = target.read_text()

            code = self._run(target, False, lambda *a, **k: "unknown")

            self.assertEqual(code, 2, "an inconclusive probe must exit non-zero")
            self.assertEqual(target.read_text(), before, "the tracked file must be untouched")

    def test_inconclusive_probe_writes_only_when_explicitly_allowed(self):
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "column_drift_report.json"
            target.write_text(json.dumps({"target": "x", "summary": {}, "column_drift": []}))

            code = self._run(target, True, lambda *a, **k: "unknown")

            self.assertEqual(code, 0, "the opt-in path must succeed")
            written = json.loads(target.read_text())
            self.assertEqual(written["summary"]["drift"], 0)
            self.assertGreater(written["summary"]["unknown"], 0)

    def test_a_real_probe_still_writes_normally(self):
        """The guard must not block the legitimate case it exists to protect."""
        calls = {"n": 0}

        def probe(table, column, *a, **k):
            # The probed set is derived from the frontend, so make the first
            # probed column drift deterministically rather than guessing a name.
            calls["n"] += 1
            return "drift" if calls["n"] == 1 else "ok"

        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "column_drift_report.json"
            code = self._run(target, False, probe)
            self.assertEqual(code, 1, "confirmed drift is a release blocker (exit 1)")
            written = json.loads(target.read_text())
            self.assertEqual(written["summary"]["drift"], len(written["column_drift"]))
            self.assertEqual(written["summary"]["drift"], 1)
            self.assertGreater(written["summary"]["ok"], 0, "the probe did reach columns")

    def test_the_report_path_is_the_planners_input(self):
        """If this moves, the guard is protecting the wrong file."""
        planner = (ROOT / "scripts" / "plan_migration_convergence.py").read_text()
        self.assertIn("column_drift_report.json", planner)
        default_out = self.module.ROOT / "supabase" / "contract" / "column_drift_report.json"
        self.assertTrue(str(default_out).endswith("supabase/contract/column_drift_report.json"))


if __name__ == "__main__":
    unittest.main()
