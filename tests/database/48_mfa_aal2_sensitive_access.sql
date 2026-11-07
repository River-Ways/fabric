-- Verify native MFA AAL2 restrictions exist on sensitive resources and RPCs.
BEGIN;

DO $test$
DECLARE
  v_table text;
  v_tables text[] := ARRAY['api_keys', 'avenize_bank_accounts', 'avenize_bank_reconciliations', 'avenize_document_links', 'avenize_goods_receipts', 'avenize_payment_allocations', 'avenize_payroll_lines', 'avenize_payroll_runs', 'bank_accounts', 'bank_transactions', 'company_documents', 'document_folders', 'documents', 'e_invoices', 'invoice_items', 'loan_repayments', 'payment_gateways', 'payment_links', 'payment_providers', 'purchase_order_items', 'purchase_orders', 'quotes', 'recurring_expenses', 'rent_payments', 'sales_orders', 'subscription_invoices', 'subscription_payments', 'webhook_deliveries', 'expense_claims', 'goods_receipt_lines', 'goods_receipts', 'invoices', 'legal_contracts', 'payment_refunds', 'payment_requests', 'payment_transactions', 'payments', 'payroll_items', 'payroll_records', 'payroll_runs', 'portal_sessions', 'receipt_documents', 'signature_requests', 'signature_signers', 'sso_sessions', 'staff', 'staff_assignments', 'staff_benefits', 'staff_commissions', 'staff_contracts', 'staff_functional_roles', 'staff_offboarding_cases', 'staff_offboarding_items', 'staff_secondary_roles', 'tax_configurations', 'tax_rules', 'webauthn_credentials', 'webhooks'];
  v_name text;
  v_args text;
BEGIN
  FOREACH v_table IN ARRAY v_tables LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_policy p
      JOIN pg_class c ON c.oid=p.polrelid
      JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname=v_table
        AND p.polname='require_aal2_for_enrolled_users'
        AND p.polpermissive=false
        AND EXISTS (SELECT 1 FROM pg_roles r WHERE r.rolname='authenticated' AND r.oid = ANY(p.polroles))
    ) THEN
      RAISE EXCEPTION 'TEST FAIL: missing restrictive AAL2 policy on %', v_table;
    END IF;
  END LOOP;

  IF has_function_privilege('anon','public.assert_aal2_if_mfa_enrolled()','EXECUTE')
     OR has_function_privilege('authenticated','public.assert_aal2_if_mfa_enrolled()','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: internal AAL2 helper is directly executable by clients';
  END IF;

  FOREACH v_name IN ARRAY ARRAY['accept_invite', 'adjust_inventory_stock', 'approve_expense_claim', 'approve_leave_request', 'approve_requisition', 'approve_sarah_action', 'cancel_invoice', 'create_invoice', 'create_sarah_action_run', 'generate_api_key', 'issue_invoice', 'record_invoice_payment', 'record_manual_payment', 'reject_sarah_action'] LOOP
    SELECT pg_get_function_identity_arguments(p.oid) INTO v_args
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname=v_name
      AND pg_get_functiondef(p.oid) LIKE '%assert_aal2_if_mfa_enrolled%';
    IF v_args IS NULL THEN
      RAISE EXCEPTION 'TEST FAIL: AAL2 helper not wired into %', v_name;
    END IF;
  END LOOP;
END
$test$;

ROLLBACK;
