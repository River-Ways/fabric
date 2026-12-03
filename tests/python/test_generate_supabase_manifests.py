import unittest

from scripts import generate_supabase_manifests as manifests
from scripts import generate_contract_manifest as contract


class SupabaseManifestTriggerTests(unittest.TestCase):
    def test_column_scoped_update_trigger_is_discovered(self):
        sql = """
        CREATE TRIGGER businesses_organization_transfer_guard
        BEFORE UPDATE OF organization_id ON public.businesses
        FOR EACH ROW EXECUTE FUNCTION public.prevent_business_organization_transfer();
        """
        self.assertEqual(
            manifests.RE_TRIGGER.findall(manifests.strip_comments(sql)),
            [("businesses_organization_transfer_guard", "businesses")],
        )

    def test_multi_column_update_trigger_is_discovered(self):
        sql = """
        CREATE TRIGGER staff_tenant_identity_guard
        BEFORE UPDATE OF business_id, user_id ON public.staff
        FOR EACH ROW EXECUTE FUNCTION public.prevent_staff_identity_transfer();
        """
        self.assertEqual(
            manifests.RE_TRIGGER.findall(manifests.strip_comments(sql)),
            [("staff_tenant_identity_guard", "staff")],
        )

    def test_actual_migration_inventory_expands_all_fifteen_tenant_guards(self):
        patterns = manifests.scan_migration_patterns()
        tenant_guards = [
            item for item in patterns["triggers"]
            if item["trigger"].startswith("tenant_business_id_immutable_")
        ]
        self.assertEqual(len(tenant_guards), 15)
        self.assertTrue(all(
            item["defined_in"] == "20261203230000_tenant_business_id_immutability.sql"
            for item in tenant_guards
        ))


    def test_tenant_transfer_guards_are_security_sensitive_contract_objects(self):
        for name in (
            "prevent_business_id_transfer",
            "prevent_business_organization_transfer",
            "prevent_staff_identity_transfer",
            "prevent_staff_self_lifecycle_update",
        ):
            self.assertTrue(contract.is_security_sensitive(name, "function", ""))


    def test_dynamic_business_id_trigger_array_is_expanded(self):
        sql = """
        DO $install$
        DECLARE v_table text; v_trigger text;
        BEGIN
          FOREACH v_table IN ARRAY ARRAY[
            'channels', 'user_goals'
          ] LOOP
            v_trigger := 'tenant_business_id_immutable_' || v_table;
            EXECUTE format(
              'CREATE TRIGGER %I BEFORE UPDATE OF business_id ON public.%I FOR EACH ROW EXECUTE FUNCTION public.prevent_business_id_transfer()',
              v_trigger, v_table
            );
          END LOOP;
        END;
        $install$;
        """
        self.assertEqual(
            manifests.extract_dynamic_tenant_triggers(sql, "tenant.sql"),
            [
                {
                    "table": "channels",
                    "trigger": "tenant_business_id_immutable_channels",
                    "defined_in": "tenant.sql",
                },
                {
                    "table": "user_goals",
                    "trigger": "tenant_business_id_immutable_user_goals",
                    "defined_in": "tenant.sql",
                },
            ],
        )


    def test_dynamic_business_id_trigger_array_is_expanded_from_unnest_loop(self):
        sql = """
        DO $install$
        DECLARE v_table text; v_trigger text;
        BEGIN
          FOR v_table IN SELECT unnest(ARRAY[
            'channels', 'user_goals'
          ]) LOOP
            v_trigger := 'tenant_business_id_immutable_' || v_table;
            EXECUTE format(
              'CREATE TRIGGER %I BEFORE UPDATE OF business_id ON public.%I FOR EACH ROW EXECUTE FUNCTION public.prevent_business_id_transfer()',
              v_trigger, v_table
            );
          END LOOP;
        END;
        $install$;
        """
        self.assertEqual(
            manifests.extract_dynamic_tenant_triggers(sql, "tenant.sql"),
            [
                {
                    "table": "channels",
                    "trigger": "tenant_business_id_immutable_channels",
                    "defined_in": "tenant.sql",
                },
                {
                    "table": "user_goals",
                    "trigger": "tenant_business_id_immutable_user_goals",
                    "defined_in": "tenant.sql",
                },
            ],
        )


if __name__ == "__main__":
    unittest.main()
