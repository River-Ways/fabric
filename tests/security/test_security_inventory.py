import unittest

from scripts.security_inventory import (
    classify, has_canonical_tenant_guard, normalize_signature, parse_execute_privileges,
)


class CanonicalTenantGuardTests(unittest.TestCase):
    def test_business_membership_helper_with_business_id_is_guard(self):
        self.assertTrue(has_canonical_tenant_guard(
            "PERFORM public.is_business_member(p_business_id);",
            "p_business_id uuid"
        ))

    def test_role_helper_with_business_id_is_guard(self):
        self.assertTrue(has_canonical_tenant_guard(
            "IF NOT has_business_role(business_id, ARRAY['owner']); THEN RAISE EXCEPTION 'denied'; END IF;",
            "business_id uuid"
        ))

    def test_unrelated_tenant_argument_is_not_guard(self):
        self.assertFalse(has_canonical_tenant_guard(
            "PERFORM public.is_business_member(other_business_id);",
            "business_id uuid, other_business_id uuid"
        ))

    def test_no_business_parameter_is_not_guard(self):
        self.assertFalse(has_canonical_tenant_guard(
            "PERFORM public.is_business_member(business_id);",
            "user_id uuid"
        ))


class ConservativeClassificationTests(unittest.TestCase):
    def test_token_variable_alone_is_not_a_caller_guard(self):
        result = classify({
            "name": "read_business_data",
            "params": "business_id uuid",
            "body": "token := input_token; RETURN token;",
            "tail": "LANGUAGE plpgsql SECURITY DEFINER SET search_path = public",
        })
        self.assertFalse(result["guarded"])
        self.assertIn("NO_CALLER_GUARD", result["flags"])
        self.assertIn("BIZID_UNGUARDED", result["flags"])


class ExecutePrivilegeSignatureTests(unittest.TestCase):
    def test_parameter_names_normalize_to_postgres_argument_types(self):
        self.assertEqual(
            normalize_signature("example_rpc", "p_business_id uuid, p_enabled boolean"),
            normalize_signature("example_rpc", "uuid, boolean"),
        )

    def test_grants_and_revokes_remain_separated_by_overload(self):
        sql = """
        GRANT EXECUTE ON FUNCTION public.example_rpc(uuid) TO authenticated;
        REVOKE EXECUTE ON FUNCTION public.example_rpc(text) FROM PUBLIC;
        """
        grants, revokes = parse_execute_privileges(sql)
        self.assertEqual(grants[normalize_signature("example_rpc", "p_id uuid")], {"authenticated"})
        self.assertEqual(revokes[normalize_signature("example_rpc", "p_id text")], {"PUBLIC"})
        self.assertNotIn(normalize_signature("example_rpc", "p_id text"), grants)

    def test_nested_type_parentheses_do_not_break_privilege_signature(self):
        sql = "GRANT EXECUTE ON FUNCTION public.price_rpc(numeric(12, 2), uuid) TO authenticated;"
        grants, revokes = parse_execute_privileges(sql)
        signature = normalize_signature("price_rpc", "p_amount numeric(12, 2), p_business_id uuid")
        self.assertEqual(grants[signature], {"authenticated"})
        self.assertEqual(revokes, {})


if __name__ == "__main__":
    unittest.main()