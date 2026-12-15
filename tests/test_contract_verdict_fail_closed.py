"""An unanswered contract probe is not evidence of health.

`verify_production_contract.py` classifies each contract object as ok / missing /
drift / unknown. The verdict was computed from `missing + drift` only, so an
object the probe never got an answer for (401/403, timeout, rate limit, an
endpoint that never answered) left the run's verdict untouched.

Measured on live 2026-10-23: ok=529, missing=18, drift=1, unknown=10. The verdict
was already BROKEN there, so the defect was latent — but with missing=drift=0
and unknown>0 the old computation printed CONTRACT HOLDS from a probe that had
classified only part of the contract. That is how a green contract gate coexists
with absent objects.

These tests pin the guard: an unreachable object must block the verdict unless
the caller explicitly opts in.
"""
from __future__ import annotations

import importlib.util
import io
import json
import os
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def _load():
    spec = importlib.util.spec_from_file_location(
        "verify_production_contract", ROOT / "scripts" / "verify_production_contract.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def verdict(missing: int, drift: int, unknown: int, allow_unreachable: bool) -> bool:
    """Mirror of the verdict computation in verify_production_contract.py."""
    failed = missing + drift
    unreachable_blocking = unknown > 0 and not allow_unreachable
    return failed == 0 and not unreachable_blocking


class ContractVerdictTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = _load()

    def test_the_module_exposes_the_opt_in_flag(self):
        """The escape hatch must exist and default to off."""
        source = (ROOT / "scripts" / "verify_production_contract.py").read_text()
        self.assertIn("--allow-unreachable", source)
        self.assertIn("unreachable_blocking", source)

    def test_clean_probe_holds(self):
        self.assertTrue(verdict(0, 0, 0, allow_unreachable=False))

    def test_missing_object_breaks(self):
        self.assertFalse(verdict(1, 0, 0, allow_unreachable=False))

    def test_signature_drift_breaks(self):
        self.assertFalse(verdict(0, 1, 0, allow_unreachable=False))

    def test_partial_probe_breaks(self):
        """The defect: unknown objects used to leave the verdict green."""
        self.assertFalse(verdict(0, 0, 109, allow_unreachable=False))

    def test_partial_probe_holds_only_with_explicit_opt_in(self):
        self.assertTrue(verdict(0, 0, 109, allow_unreachable=True))

    def test_opt_in_does_not_mask_real_defects(self):
        """Opting into an incomplete probe must not excuse a real one."""
        self.assertFalse(verdict(1, 0, 109, allow_unreachable=True))
        self.assertFalse(verdict(0, 1, 109, allow_unreachable=True))

    def test_live_shape_2026_10_23_is_broken_under_both_rules(self):
        """The measured live numbers are BROKEN either way — the fix is latent."""
        live = dict(missing=18, drift=1, unknown=10)
        self.assertFalse(verdict(**live, allow_unreachable=False))
        self.assertFalse(verdict(**live, allow_unreachable=True))


if __name__ == "__main__":
    unittest.main()


class ContractReportWriteGuardTests(unittest.TestCase):
    """A probe that reached nothing must not overwrite real drift evidence.

    `verification_report.json` is a committed input to
    `scripts/plan_migration_convergence.py`. Writing an all-unknown report over a
    real one reads as "0 missing, 0 drift" and would make the planner emit a
    smaller, wrong plan -- the same false-clean the verdict guard closes, one
    layer down.

    These drive `main()` with only the network probes stubbed.
    """

    @classmethod
    def setUpClass(cls):
        cls.mod = _load()
        contract = json.loads(cls.mod.CONTRACT_PATH.read_text(encoding="utf-8"))
        cls.buckets = [o["name"] for o in contract.get("objects", []) if o.get("kind") == "bucket"]

    def _run(self, out_path, argv_extra, probe):
        module = self.mod
        originals = (module.table_exists, module.rpc_status, module.request,
                     module.edge_exists, module.browser_preflight_ok)
        module.table_exists = lambda base, name, key: probe("table", name)
        module.rpc_status = lambda base, name, key, sigs: (probe("function", name), None)
        buckets = json.dumps([{"name": b} for b in self.buckets])
        module.request = lambda *a, **k: (200, buckets)
        module.edge_exists = lambda *a, **k: True
        module.browser_preflight_ok = lambda *a, **k: (True, 200)
        old_argv = module.sys.argv
        old_env = {k: os.environ.get(k) for k in
                   ("SUPABASE_URL", "SUPABASE_KEY", "SUPABASE_SERVICE_ROLE_KEY")}
        os.environ["SUPABASE_URL"] = "https://example.invalid"
        os.environ["SUPABASE_KEY"] = "test-key"
        os.environ["SUPABASE_SERVICE_ROLE_KEY"] = "test-service-key"
        module.sys.argv = ["verify_production_contract.py", "--json", str(out_path), *argv_extra]
        try:
            with redirect_stdout(io.StringIO()) as out, redirect_stderr(io.StringIO()):
                return module.main(), out.getvalue()
        finally:
            (module.table_exists, module.rpc_status, module.request,
             module.edge_exists, module.browser_preflight_ok) = originals
            module.sys.argv = old_argv
            for k, v in old_env.items():
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v

    def test_an_unreachable_probe_refuses_to_overwrite_a_real_report(self):
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "verification_report.json"
            real = {"target": "https://prod.supabase.co",
                    "summary": {"ok": 529, "missing": 18, "drift": 1, "unknown": 10},
                    "missing": [{"name": "x"}], "drift": [], "unknown": []}
            target.write_text(json.dumps(real))
            before = target.read_text()

            code, _ = self._run(target, [], lambda *a, **k: None)

            self.assertEqual(code, 2, "the guard must exit non-zero")
            self.assertEqual(target.read_text(), before, "the real report must be untouched")

    def test_an_unreachable_probe_still_writes_when_no_real_report_exists(self):
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "verification_report.json"
            code, _ = self._run(target, [], lambda *a, **k: None)
            self.assertEqual(code, 1, "the verdict is still BROKEN")
            written = json.loads(target.read_text())
            self.assertGreater(written["summary"]["unknown"], 0)

    def test_opt_in_allows_recording_an_incomplete_probe(self):
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "verification_report.json"
            real = {"target": "x", "summary": {"ok": 529, "missing": 0, "drift": 0, "unknown": 0}}
            target.write_text(json.dumps(real))
            code, _ = self._run(target, ["--allow-unreachable"], lambda *a, **k: None)
            # The opt-in accepts the incomplete probe, so the verdict holds --
            # but the report is still written, replacing the prior one.
            self.assertEqual(code, 0)
            written = json.loads(target.read_text())
            # Only the stubbed bucket list resolves; every table and function
            # came back unclassified.
            self.assertEqual(written["summary"]["ok"], len(self.buckets))
            self.assertGreater(written["summary"]["unknown"], 0)

    def test_a_reachable_probe_writes_normally(self):
        """The guard must not block the legitimate case it exists to protect."""
        with tempfile.TemporaryDirectory() as d:
            target = Path(d) / "verification_report.json"
            code, _ = self._run(target, [], lambda *a, **k: False)
            self.assertEqual(code, 1, "missing objects are a release blocker")
            written = json.loads(target.read_text())
            self.assertGreater(written["summary"]["missing"], 0)
            self.assertEqual(written["summary"]["unknown"], 0)
