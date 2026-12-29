"""Fail-closed tests for disposable production-certification identity safety."""
from __future__ import annotations
import importlib.util, signal, unittest
from pathlib import Path
from unittest.mock import patch
ROOT=Path(__file__).resolve().parents[2]
PATH=ROOT/"scripts"/"governance"/"production_certification.py"
def load_certification():
    old_int,old_term=signal.getsignal(signal.SIGINT),signal.getsignal(signal.SIGTERM)
    spec=importlib.util.spec_from_file_location("production_certification_under_test",PATH)
    if spec is None or spec.loader is None: raise RuntimeError("could not load certification module")
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    signal.signal(signal.SIGINT,old_int);signal.signal(signal.SIGTERM,old_term)
    return module
CERT=load_certification()
class ProductionCertificationSafetyTests(unittest.TestCase):
    def setUp(self):
        CERT.E2E_EMAIL="";CERT.E2E_PASSWORD="";CERT.SERVICE_KEY=""
        CERT.TEMP_USER_ID="";CERT.TEMP_EMAIL="";CERT.TEMP_ADMIN=False
        CERT.CLEANUP_BASE="";CERT.CLEANUP_FAILED=False
    def test_persistent_e2e_identity_is_refused(self):
        CERT.E2E_EMAIL="persistent@example.invalid";CERT.E2E_PASSWORD="not-a-real-password"
        with patch.object(CERT,"http_probe") as probe:
            result=CERT.ensure_e2e_identity("https://example.invalid")
        self.assertEqual(result[0:2],("",""));self.assertIn("refused",result[2]);probe.assert_not_called()
    def test_cleanup_failure_retains_identity_for_retry_and_blocks(self):
        CERT.SERVICE_KEY="test-service-key";CERT.TEMP_USER_ID="00000000-0000-0000-0000-000000000099"
        CERT.TEMP_EMAIL="avenize-cert-1234567890@example.com";CERT.TEMP_ADMIN=True
        with patch.object(CERT,"http_probe",return_value=(500,"simulated cleanup failure")) as probe:
            CERT.cleanup_e2e_identity("https://example.invalid")
        self.assertTrue(CERT.CLEANUP_FAILED);self.assertTrue(CERT.TEMP_ADMIN);self.assertTrue(CERT.TEMP_USER_ID);probe.assert_called_once()
    def test_confirmed_cleanup_deactivates_admin_before_deleting_identity(self):
        CERT.SERVICE_KEY="test-service-key";CERT.TEMP_USER_ID="00000000-0000-0000-0000-000000000099"
        CERT.TEMP_EMAIL="avenize-cert-1234567890@example.com";CERT.TEMP_ADMIN=True
        with patch.object(CERT,"http_probe",side_effect=[(200,"true"),(204,"")]) as probe:
            CERT.cleanup_e2e_identity("https://example.invalid")
        self.assertFalse(CERT.CLEANUP_FAILED);self.assertFalse(CERT.TEMP_ADMIN)
        self.assertEqual(CERT.TEMP_USER_ID,"");self.assertEqual(CERT.TEMP_EMAIL,"");self.assertEqual(probe.call_count,2)
    def test_production_certification_requires_explicit_mutation_opt_in(self):
        with patch.dict("os.environ",{"ENABLE_PRODUCTION_MUTATION_TESTS":"0"}):
            self.assertEqual(CERT.main(),2)
if __name__=="__main__":unittest.main()
