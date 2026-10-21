import unittest
from pathlib import Path
import importlib.util

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("replica_ads_gate", ROOT / "scripts/replica_ads_gate.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

class ReplicaGateTests(unittest.TestCase):
    def test_inventory_marks_critical_routes_unverified(self):
        src = '<Route path="/app/crm" element={<CRM />} />\n<Route path="/app/marketplace" element={<Market />} />'
        rows = module.inventory(src)
        self.assertEqual(len(rows), 2)
        self.assertEqual(rows[0]["priority"], "must")
        self.assertEqual(rows[0]["status"], "untested")
        self.assertEqual(rows[1]["status"], "deferred")
        self.assertEqual(module.evaluate(rows)["ads_gate"], "NO-GO")

    def test_unsubstantiated_verified_status_cannot_pass(self):
        rows = [{"route": "/app/crm", "priority": "must", "status": "verified", "evidence": ""}]
        self.assertEqual(module.evaluate(rows)["ads_gate"], "NO-GO")

    def test_evidence_does_not_certify_external_gate(self):
        rows = [{"route": "/app/crm", "priority": "must", "status": "verified", "evidence": "test:crm"}]
        self.assertEqual(module.evaluate(rows)["ads_gate"], "REQUIRES_EXTERNAL_GATE_EVIDENCE")

    def test_redirect_alias_does_not_count_as_verified_feature(self):
        rows = module.inventory('<Route path="/crm" element={<Navigate to="/app/crm" replace />} />')
        self.assertEqual(rows[0]["priority"], "should")
        self.assertIn("Redirect only", rows[0]["notes"])

    def test_critical_payment_and_authorization_routes(self):
        src = '\n'.join(
            '<Route path="/app/%s" element={<Page />} />' % name
            for name in ("payments", "payroll", "onboarding", "organization", "export", "audit-log")
        )
        rows = module.inventory(src)
        self.assertEqual(len(rows), 6)
        self.assertTrue(all(row["priority"] == "must" for row in rows))

    def test_substring_does_not_create_false_criticality(self):
        rows = module.inventory('<Route path="/public/crmish" element={<Page />} />')
        self.assertEqual(rows[0]["priority"], "should")

    def test_nested_app_routes_resolve_to_full_paths(self):
        src = ('<Route path="/app" element={<Shell />} >\n'
               '<Route path="crm" element={<CRM />} />\n'
               '<Route path="subscription" element={<Subscription />} />\n'
               '</Route>')
        rows = module.inventory(src)
        by_path = {row["route"]: row for row in rows}
        self.assertIn("/app/crm", by_path)
        self.assertIn("/app/subscription", by_path)
        self.assertEqual(by_path["/app/crm"]["module"], "crm")
        self.assertEqual(by_path["/app/crm"]["priority"], "must")

    def test_missing_evidence_field_is_no_go(self):
        rows = [{"route": "/app/crm", "priority": "must", "status": "verified"}]
        self.assertEqual(module.evaluate(rows)["ads_gate"], "NO-GO")

    def test_component_named_navigate_elsewhere_is_not_redirect(self):
        rows = module.inventory('<Route path="/app/crm" element={<CRMNavigateHelper />} />')
        self.assertEqual(rows[0]["priority"], "must")
        self.assertNotIn("Redirect only", rows[0]["notes"])

    def test_empty_inventory_is_no_go(self):
        self.assertEqual(module.evaluate([])["ads_gate"], "NO-GO")

if __name__ == "__main__":
    unittest.main()
