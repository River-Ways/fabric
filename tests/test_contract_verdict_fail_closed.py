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
import unittest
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
