-- Organization structure group-scope RLS contract.

DO $$
DECLARE
  v_name TEXT;
  v_policy RECORD;
  v_expression TEXT;
  v_required TEXT[] := ARRAY[
    'departments_select_accessible_business',
    'departments_manage_group_scope',
    'teams_select_accessible_business',
    'teams_manage_group_scope',
    'staff_assignments_select_accessible_business',
    'staff_select_accessible_business'
  ];
BEGIN
  FOREACH v_name IN ARRAY v_required LOOP
    SELECT policyname, tablename, concat_ws(' ', qual, with_check) AS expression
    INTO v_policy
    FROM pg_policies
    WHERE schemaname = 'public'
      AND policyname = v_name;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'FAIL: organization group-scope policy missing: %', v_name;
    END IF;
    v_expression := lower(v_policy.expression);
    IF position('is_business_member' IN v_expression) = 0
       AND position('get_current_accessible_businesses' IN v_expression) = 0 THEN
      RAISE EXCEPTION 'FAIL: organization policy % does not use canonical business scope', v_name;
    END IF;
  END LOOP;

  FOREACH v_name IN ARRAY ARRAY['departments_manage_group_scope','teams_manage_group_scope','staff_assignments_select_accessible_business'] LOOP
    SELECT concat_ws(' ', qual, with_check) INTO v_expression
    FROM pg_policies
    WHERE schemaname='public' AND policyname=v_name;
    IF position('organization_scope' IN lower(v_expression)) = 0
       OR position('group_owner' IN lower(v_expression)) = 0
       OR position('group_admin' IN lower(v_expression)) = 0 THEN
      RAISE EXCEPTION 'FAIL: % is not limited to organization-scope group roles', v_name;
    END IF;
  END LOOP;

  -- Staff assignments remain read-only to clients; mutations go through the
  -- SECURITY DEFINER replace_team_members RPC.
  IF has_table_privilege('authenticated', 'public.staff_assignments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.staff_assignments', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.staff_assignments', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated clients regained direct staff_assignments write privileges';
  END IF;

  -- Adding a group-scoped staff row policy must not widen private HR columns.
  IF has_column_privilege('authenticated', 'public.staff', 'date_of_birth', 'SELECT')
     OR has_column_privilege('authenticated', 'public.staff', 'emergency_contact', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: group-scope staff read policy bypasses column-level HR privacy';
  END IF;
END
$$;
