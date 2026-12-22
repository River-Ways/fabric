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



class PartialProbeIsAlsoInconclusiveTests(unittest.TestCase):
    """A probe that classifies only a minority of its targets is inconclusive.

    The original guard refused only the degenerate case (ok == 0 and drift == 0).
    A run can classify a handful of columns and leave the rest unknown, and that
    still overwrote the tracked input to the convergence planner.

    Measured live 2026-10-23: probed=600, ok=0, drift=16, unknown=584 — 2.7%
    classified, and the guard let it through because drift was non-zero.
    """

    @classmethod
    def setUpClass(cls):
        cls.mod = _load()

    @staticmethod
    def _inconclusive(probed: int, ok: int, drift: int) -> bool:
        """Mirror of the guard in verify_production_columns.py."""
        classified = ok + drift
        return classified * 2 <= probed

    def test_degenerate_probe_is_inconclusive(self):
        self.assertTrue(self._inconclusive(600, 0, 0))

    def test_the_live_partial_probe_is_inconclusive(self):
        """The defect: 16 of 600 classified used to be written."""
        self.assertTrue(self._inconclusive(600, 0, 16))

    def test_a_bare_majority_is_inconclusive(self):
        self.assertTrue(self._inconclusive(100, 0, 50))

    def test_a_classified_majority_is_conclusive(self):
        self.assertFalse(self._inconclusive(100, 0, 51))
        self.assertFalse(self._inconclusive(100, 50, 50 + 1))

    def test_a_fully_classified_probe_is_conclusive(self):
        self.assertFalse(self._inconclusive(16, 0, 16))
        self.assertFalse(self._inconclusive(600, 584, 16))

    def test_the_guard_is_wired_into_the_script(self):
        source = (ROOT / "scripts" / "verify_production_columns.py").read_text()
        self.assertIn("classified", source)
        self.assertIn("classified * 2 <= len(probes)", source)


class DeniedProvesPresentTests(unittest.TestCase):
    """42501 may only count as proof-of-presence after precedence is calibrated.

    Postgres resolves column references during parse analysis, before the
    privilege check, so on a real Supabase/PostgREST endpoint an absent column
    reports 42703 even when the table is denied. That is what lets a publishable
    key classify columns at all. The safety property is the converse: if the
    endpoint does NOT behave that way, a denial must stay 'unknown' rather than
    becoming a false 'ok'.
    """

    @classmethod
    def setUpClass(cls):
        cls.module = _load()

    def _stub(self, code, body):
        calls = []

        def request(url, key):
            calls.append(url)
            return code, body

        return request, calls

    def test_denial_is_unknown_without_calibration(self):
        m = self.module
        orig = m.request
        m.request, _ = self._stub(401, '{"code":"42501","message":"permission denied for table t"}')
        try:
            verdict = m.probe_column("https://x.invalid", "k", "t", "c", denied_proves_present=False)
        finally:
            m.request = orig
        self.assertEqual(verdict, "unknown", "an uncalibrated denial must not become a false ok")

    def test_denial_is_ok_once_calibrated(self):
        m = self.module
        orig = m.request
        m.request, _ = self._stub(401, '{"code":"42501","message":"permission denied for table t"}')
        try:
            verdict = m.probe_column("https://x.invalid", "k", "t", "c", denied_proves_present=True)
        finally:
            m.request = orig
        self.assertEqual(verdict, "ok")

    def test_absent_column_is_drift_even_when_calibrated(self):
        """The calibration must never mask real drift."""
        m = self.module
        orig = m.request
        m.request, _ = self._stub(400, '{"code":"42703","message":"column t.c does not exist"}')
        try:
            verdict = m.probe_column("https://x.invalid", "k", "t", "c", denied_proves_present=True)
        finally:
            m.request = orig
        self.assertEqual(verdict, "drift")

    def test_calibration_requires_the_42703_case(self):
        """An endpoint that answers the same way for both columns is not calibrated."""
        m = self.module
        orig = m.request

        def always_denied(url, key):
            return 401, '{"code":"42501"}'

        m.request = always_denied
        try:
            ok, detail = m.calibrate_precedence("https://x.invalid", "k", ["t"])
        finally:
            m.request = orig
        self.assertFalse(ok, "precedence must not be assumed")
        self.assertIn("strict mode", detail)

    def test_calibration_succeeds_on_the_real_precedence(self):
        m = self.module
        orig = m.request

        def real_endpoint(url, key):
            if "avenize_absent_probe_column_xyz" in url:
                return 400, '{"code":"42703","message":"column does not exist"}'
            return 401, '{"code":"42501","message":"permission denied for table t"}'

        m.request = real_endpoint
        try:
            ok, detail = m.calibrate_precedence("https://x.invalid", "k", ["t"])
        finally:
            m.request = orig
        self.assertTrue(ok, detail)


if __name__ == "__main__":
    unittest.main()
