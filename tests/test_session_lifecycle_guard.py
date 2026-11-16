import unittest

from scripts.check_session_lifecycle import find_unscoped_sign_outs, has_pinned_security_definer_search_path


class SignOutScopeScannerTests(unittest.TestCase):
    def test_empty_search_path_is_accepted_for_security_definer_rpc(self):
        self.assertTrue(has_pinned_security_definer_search_path(
            "SECURITY DEFINER SET search_path = ''"
        ))

    def test_unpinned_or_caller_controlled_search_path_is_rejected(self):
        self.assertFalse(has_pinned_security_definer_search_path("SECURITY DEFINER"))
        self.assertFalse(has_pinned_security_definer_search_path(
            "SECURITY DEFINER SET search_path = public, pg_temp"
        ))

    def test_empty_sign_out_is_unscoped(self):
        self.assertEqual(find_unscoped_sign_outs("client.auth.signOut();"), [1])

    def test_empty_options_object_is_unscoped(self):
        self.assertEqual(find_unscoped_sign_outs("client.auth.signOut({});"), [1])

    def test_nested_scope_expression_is_explicit(self):
        source = "client.auth.signOut({ audit: buildAudit(foo()), scope: resolveScope() });"
        self.assertEqual(find_unscoped_sign_outs(source), [])

    def test_scope_in_comment_does_not_count(self):
        source = "client.auth.signOut({ /* scope: 'local' */ });"
        self.assertEqual(find_unscoped_sign_outs(source), [1])

    def test_scope_text_inside_string_does_not_count(self):
        source = 'client.auth.signOut({ note: "scope: local" });'
        self.assertEqual(find_unscoped_sign_outs(source), [1])

    def test_multiline_unscoped_call_reports_call_line(self):
        source = "client.auth.signOut(\n  {}\n);"
        self.assertEqual(find_unscoped_sign_outs(source), [1])

    def test_comment_examples_are_not_treated_as_executable_calls(self):
        source = "// client.auth.signOut() is intentionally not called here\n"
        self.assertEqual(find_unscoped_sign_outs(source), [])

    def test_string_examples_are_not_treated_as_executable_calls(self):
        source = 'const docs = ".signOut() must specify scope";'
        self.assertEqual(find_unscoped_sign_outs(source), [])

    def test_unscoped_call_is_not_hidden_by_comment_text(self):
        source = "client.auth.signOut({ /* scope: local */ });"
        self.assertEqual(find_unscoped_sign_outs(source), [1])


if __name__ == "__main__":
    unittest.main()
