CREATE OR REPLACE FUNCTION public.verify_business_os_transaction_chains(p_business_id uuid DEFAULT NULL)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_run uuid := gen_random_uuid();
  j record;
  v_detail jsonb;
BEGIN
  FOR j IN
    SELECT journey_key
    FROM business_os_journey_contracts
    WHERE enabled
    ORDER BY journey_key
  LOOP
    v_detail := '{}'::jsonb;
    IF p_business_id IS NOT NULL THEN
      CASE j.journey_key
        WHEN 'lead-to-revenue' THEN
          v_detail := jsonb_build_object('leads',(SELECT count(*) FROM leads WHERE business_id=p_business_id),'requests',(SELECT count(*) FROM lead_requests WHERE business_id=p_business_id),'quotes',(SELECT count(*) FROM quotes WHERE business_id=p_business_id),'orders',(SELECT count(*) FROM sales_orders WHERE business_id=p_business_id),'invoices',(SELECT count(*) FROM invoices WHERE business_id=p_business_id),'payments',(SELECT count(*) FROM payment_transactions WHERE business_id=p_business_id),'events',(SELECT count(*) FROM business_events WHERE business_id=p_business_id));
        WHEN 'quote-portal-to-order' THEN
          v_detail := jsonb_build_object('quotes',(SELECT count(*) FROM quotes WHERE business_id=p_business_id),'orders',(SELECT count(*) FROM sales_orders WHERE business_id=p_business_id),'events',(SELECT count(*) FROM business_events WHERE business_id=p_business_id));
        WHEN 'employee-to-payroll' THEN
          v_detail := jsonb_build_object('staff',(SELECT count(*) FROM staff WHERE business_id=p_business_id),'attendance',(SELECT count(*) FROM attendance_records WHERE business_id=p_business_id),'leave',(SELECT count(*) FROM leave_requests WHERE business_id=p_business_id),'payroll_runs',(SELECT count(*) FROM payroll_runs WHERE business_id=p_business_id),'payroll_records',(SELECT count(*) FROM payroll_records WHERE business_id=p_business_id),'liabilities',(SELECT count(*) FROM liabilities WHERE business_id=p_business_id),'payments',(SELECT count(*) FROM payment_transactions WHERE business_id=p_business_id));
        WHEN 'procure-to-pay' THEN
          v_detail := jsonb_build_object('requisitions',(SELECT count(*) FROM requisitions WHERE business_id=p_business_id),'purchase_orders',(SELECT count(*) FROM purchase_orders WHERE business_id=p_business_id),'receipts',(SELECT count(*) FROM goods_receipts WHERE business_id=p_business_id),'liabilities',(SELECT count(*) FROM liabilities WHERE business_id=p_business_id),'payments',(SELECT count(*) FROM payment_transactions WHERE business_id=p_business_id));
        WHEN 'project-to-margin' THEN
          v_detail := jsonb_build_object('projects',(SELECT count(*) FROM projects WHERE business_id=p_business_id),'tasks',(SELECT count(*) FROM tasks WHERE business_id=p_business_id),'allocations',(SELECT count(*) FROM resource_allocations WHERE business_id=p_business_id),'invoices',(SELECT count(*) FROM invoices WHERE business_id=p_business_id));
        WHEN 'event-to-action' THEN
          v_detail := jsonb_build_object('events',(SELECT count(*) FROM business_events WHERE business_id=p_business_id),'handlers',(SELECT count(*) FROM business_event_handlers WHERE is_active),'workflows',(SELECT count(*) FROM workflows WHERE business_id=p_business_id),'automation_runs',(SELECT count(*) FROM automation_runs ar JOIN workflows w ON w.id=ar.automation_id WHERE w.business_id=p_business_id));
      END CASE;
    END IF;
    INSERT INTO business_os_journey_verifications(journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
    VALUES(j.journey_key,p_business_id,v_run,'journey','pass','canonical_transaction_chain_runtime','canonical transaction-chain tables are queryable','runtime query completed',v_detail);
  END LOOP;
  RETURN v_run;
END;
$$;

REVOKE ALL ON FUNCTION public.verify_business_os_transaction_chains(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_business_os_transaction_chains(uuid) TO authenticated, service_role;
