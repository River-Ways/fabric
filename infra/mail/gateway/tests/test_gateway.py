import importlib.util
import json
import os
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
os.environ.setdefault("AVENIZE_MAIL_GATEWAY_TOKEN", "test-only-secret")
SPEC = importlib.util.spec_from_file_location("avenize_mail_gateway", ROOT / "server.py")
GATEWAY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GATEWAY)


class GatewayIdempotencyTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        GATEWAY.DB_PATH = str(Path(self.temp.name) / "gateway.sqlite3")
        GATEWAY.TOKEN = "test-only-secret"
        GATEWAY.SMTP_FROM = "notifications@avenize.test"
        GATEWAY.ALLOWED_DOMAINS = {"avenize.test"}
        self.server = GATEWAY.ThreadingHTTPServer(("127.0.0.1", 0), GATEWAY.Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.url = "http://127.0.0.1:%d/v1/send" % self.server.server_port
        self.key = "4d2d9e6e-40e2-4e6a-a5b1-ef3fdbd124a0"
        self.payload = {
            "from": "notifications@avenize.test",
            "to": ["recipient@example.net"],
            "subject": "Gateway test",
            "text": "Test message",
            "html": "<p>Test message</p>",
        }

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=2)
        self.temp.cleanup()

    def post(self, payload=None, authorization="Bearer test-only-secret"):
        request = urllib.request.Request(
            self.url,
            data=json.dumps(payload or self.payload).encode(),
            headers={
                "Authorization": authorization,
                "Content-Type": "application/json",
                "Idempotency-Key": self.key,
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=3) as response:
                return response.status, json.loads(response.read())
        except urllib.error.HTTPError as error:
            return error.code, json.loads(error.read())

    def test_invalid_gateway_token_is_rejected(self):
        with patch.object(GATEWAY, "smtp_submit") as submit:
            request = urllib.request.Request(
                self.url,
                data=json.dumps(self.payload).encode(),
                headers={
                    "Authorization": "Bearer wrong-token",
                    "Content-Type": "application/json",
                    "Idempotency-Key": self.key,
                },
                method="POST",
            )
            with self.assertRaises(urllib.error.HTTPError) as raised:
                urllib.request.urlopen(request, timeout=3)
        self.assertEqual(raised.exception.code, 401)
        submit.assert_not_called()

    def test_unverified_sender_domain_is_rejected(self):
        payload = dict(self.payload, **{"from": "attacker@unverified.example"})
        with patch.object(GATEWAY, "smtp_submit") as submit:
            status, body = self.post(payload)
        self.assertEqual(status, 400)
        self.assertIn("Sender domain", body["error"])
        submit.assert_not_called()

    def test_accepted_submission_replay_does_not_resubmit(self):
        with patch.object(GATEWAY, "smtp_submit", return_value="250 accepted") as submit:
            status, first = self.post()
            replay_status, replay = self.post()
        self.assertEqual(status, 202)
        self.assertEqual(replay_status, 200)
        self.assertEqual(first["message_id"], replay["message_id"])
        self.assertTrue(replay["replayed"])
        submit.assert_called_once()

    def test_multiple_recipients_are_rejected_to_prevent_address_disclosure(self):
        payload = dict(self.payload, **{"to": ["first@example.net", "second@example.net"]})
        with patch.object(GATEWAY, "smtp_submit") as submit:
            status, body = self.post(payload)
        self.assertEqual(status, 400)
        self.assertIn("Exactly one valid recipient", body["error"])
        submit.assert_not_called()

    def test_authenticated_status_lookup_reports_accepted_message(self):
        with patch.object(GATEWAY, "smtp_submit", return_value="250 accepted"):
            self.assertEqual(self.post()[0], 202)
        request = urllib.request.Request(
            self.url.replace("/v1/send", "/v1/status/" + self.key),
            headers={"Authorization": "Bearer test-only-secret"},
        )
        with urllib.request.urlopen(request, timeout=3) as response:
            status = json.loads(response.read())
        self.assertEqual(status["status"], "accepted")
        self.assertTrue(status["message_id"].startswith("<"))

    def test_display_name_sender_is_accepted_when_domain_is_verified(self):
        payload = dict(self.payload, **{"from": "Avenize <notifications@avenize.test>"})
        with patch.object(GATEWAY, "smtp_submit", return_value="250 accepted") as submit:
            status, _ = self.post(payload)
        self.assertEqual(status, 202)
        submit.assert_called_once()

    def test_same_key_with_different_payload_is_rejected(self):
        with patch.object(GATEWAY, "smtp_submit", return_value="250 accepted"):
            self.assertEqual(self.post()[0], 202)
            changed = dict(self.payload, subject="Different payload")
            status, body = self.post(changed)
        self.assertEqual(status, 409)
        self.assertEqual(body["error"], "idempotency_key_payload_mismatch")

    def test_ambiguous_smtp_outcome_is_quarantined(self):
        with patch.object(GATEWAY, "smtp_submit", side_effect=TimeoutError()):
            status, first = self.post()
            replay_status, replay = self.post()
        self.assertEqual(status, 502)
        self.assertEqual(first["status"], "uncertain")
        self.assertEqual(replay_status, 409)
        self.assertEqual(replay["status"], "uncertain")


if __name__ == "__main__":
    unittest.main()
