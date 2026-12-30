from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "check_rpc_authorization", ROOT / "scripts" / "check_rpc_authorization.py"
)
assert SPEC and SPEC.loader
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)


def definition(name: str, body: str, args: str = "") -> dict:
    return {
        "name": name,
        "args": args,
        "returns": "boolean",
        "body": body,
        "secdef": True,
        "file": "fixture.sql",
    }


def analyze(definitions: dict, reachability: dict | None) -> list[dict]:
    with (
        patch.object(AUDIT, "collect_definitions", return_value=definitions),
        patch.object(AUDIT, "client_reachability_from_db", return_value=reachability),
    ):
        return AUDIT.analyze()


class RpcAuthorizationReachabilityTests(unittest.TestCase):
    def test_service_role_only_writer_is_not_a_client_rpc_finding(self) -> None:
        findings = analyze(
            {
                "internal_writer": definition(
                    "internal_writer",
                    "INSERT INTO public.internal_events(id) VALUES (gen_random_uuid());",
                    "p_actor_id uuid",
                )
            },
            {"internal_writer": {"anon": False, "authenticated": False}},
        )
        self.assertEqual(findings, [])

    def test_authenticated_only_unguarded_writer_is_advisory(self) -> None:
        findings = analyze(
            {
                "authenticated_writer": definition(
                    "authenticated_writer",
                    "UPDATE public.records SET status = 'changed';",
                )
            },
            {"authenticated_writer": {"anon": False, "authenticated": True}},
        )
        self.assertEqual(len(findings), 1)
        self.assertEqual(findings[0]["rule"], "UNGUARDED_WRITER")
        self.assertEqual(findings[0]["severity"], "P1")

    def test_unregistered_anon_writer_is_blocking(self) -> None:
        findings = analyze(
            {
                "dangerous_writer": definition(
                    "dangerous_writer",
                    "UPDATE public.records SET status = 'changed';",
                )
            },
            {"dangerous_writer": {"anon": True, "authenticated": False}},
        )
        self.assertEqual(len(findings), 1)
        self.assertEqual(findings[0]["rule"], "UNGUARDED_ANON_WRITER")
        self.assertEqual(findings[0]["severity"], "P0")

    def test_registered_portal_acceptance_is_pre_auth_advisory_not_p0(self) -> None:
        findings = analyze(
            {
                "accept_portal_invitation": definition(
                    "accept_portal_invitation",
                    "UPDATE public.portal_invitations SET status = 'accepted';",
                )
            },
            {"accept_portal_invitation": {"anon": True, "authenticated": True}},
        )
        self.assertEqual(len(findings), 1)
        self.assertEqual(findings[0]["rule"], "UNGUARDED_WRITER")
        self.assertEqual(findings[0]["severity"], "P1")

    def test_chat_read_membership_query_is_recognized_as_authorization(self) -> None:
        body = """
            IF NOT EXISTS (
                SELECT 1 FROM public.staff s
                WHERE s.user_id = (SELECT auth.uid())
                  AND s.business_id = v_business_id
                  AND s.is_active = true
            ) THEN
                RETURN false;
            END IF;
            UPDATE public.chat_conversations
            SET unread_count = 0
            WHERE id = p_conversation_id AND business_id = v_business_id;
        """
        self.assertIsNotNone(AUDIT.GUARD_RE.search(body))

    def test_meeting_guest_write_is_scoped_to_meeting_and_bearer_token(self) -> None:
        body = """
            SELECT p.guest_name
            FROM public.meeting_participants p
            WHERE p.meeting_id = p_meeting_id
              AND p.guest_token = p_guest_token
              AND p.status IN ('invited', 'joined', 'left');
            INSERT INTO public.meeting_chat_messages(meeting_id, guest_token)
            VALUES (p_meeting_id, p_guest_token);
        """
        self.assertIsNotNone(AUDIT.GUARD_RE.search(body))


if __name__ == "__main__":
    unittest.main()
