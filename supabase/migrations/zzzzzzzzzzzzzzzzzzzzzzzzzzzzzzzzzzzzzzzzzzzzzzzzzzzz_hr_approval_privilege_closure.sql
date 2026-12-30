-- Final HR privilege closure.
-- This 52-z migration sorts after the current 51-z trusted-internal closure
-- and reasserts HR invariants after 998_create_all_missing_tables blanket grants.
-- Clients read via SELECT RLS policies; lifecycle writes use guarded RPCs.
DO $closure$
DECLARE v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['leave_requests','leave_balances','expense_claims'] LOOP
    IF to_regclass(format('public.%I',v_table)) IS NULL THEN
      RAISE EXCEPTION 'HR privilege closure: required table public.% is missing', v_table;
    END IF;
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM PUBLIC, anon, authenticated',v_table);
    EXECUTE format('GRANT SELECT ON TABLE public.%I TO authenticated',v_table);
  END LOOP;
  IF to_regprocedure('public.update_leave_balance(uuid,uuid,numeric,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) FROM PUBLIC, anon, authenticated;
  END IF;

  -- Reassert the precise RPC allow-list after 998's blanket function grant.
  REVOKE ALL ON FUNCTION public.submit_leave_request(uuid,uuid,date,date,boolean,text,text) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.submit_leave_request(uuid,uuid,date,date,boolean,text,text) TO authenticated;
  REVOKE ALL ON FUNCTION public.approve_leave_request(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.approve_leave_request(uuid,uuid,text) TO authenticated;
  REVOKE ALL ON FUNCTION public.reject_leave_request(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.reject_leave_request(uuid,uuid,text) TO authenticated;
  REVOKE ALL ON FUNCTION public.submit_expense_claim(uuid,uuid,numeric,text,text,date,text[]) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.submit_expense_claim(uuid,uuid,numeric,text,text,date,text[]) TO authenticated;
  REVOKE ALL ON FUNCTION public.approve_expense_claim(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.approve_expense_claim(uuid,uuid,text) TO authenticated;
  REVOKE ALL ON FUNCTION public.reject_expense_claim(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.reject_expense_claim(uuid,uuid,text) TO authenticated;
  REVOKE ALL ON FUNCTION public.mark_expense_claim_reimbursed(uuid,uuid) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.mark_expense_claim_reimbursed(uuid,uuid) TO authenticated;
END
$closure$;

DO $assert$
DECLARE v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['leave_requests','leave_balances','expense_claims'] LOOP
    IF NOT has_table_privilege('authenticated',format('public.%I',v_table),'SELECT')
       OR has_table_privilege('authenticated',format('public.%I',v_table),'INSERT')
       OR has_table_privilege('authenticated',format('public.%I',v_table),'UPDATE')
       OR has_table_privilege('authenticated',format('public.%I',v_table),'DELETE')
       OR has_table_privilege('anon',format('public.%I',v_table),'SELECT')
       OR has_table_privilege('anon',format('public.%I',v_table),'INSERT')
       OR has_table_privilege('anon',format('public.%I',v_table),'UPDATE')
       OR has_table_privilege('anon',format('public.%I',v_table),'DELETE') THEN
      RAISE EXCEPTION 'HR privilege closure failed for public.%',v_table;
    END IF;
  END LOOP;
  IF to_regprocedure('public.update_leave_balance(uuid,uuid,numeric,text)') IS NOT NULL
     AND (has_function_privilege('authenticated','public.update_leave_balance(uuid,uuid,numeric,text)','EXECUTE')
       OR has_function_privilege('anon','public.update_leave_balance(uuid,uuid,numeric,text)','EXECUTE')) THEN
    RAISE EXCEPTION 'HR privilege closure: legacy leave balance mutator remains executable';
  END IF;
END
$assert$;
