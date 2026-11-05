-- Follow-up to security_launch_hardening_v3.
-- Keep the applied migration immutable; repair only the policies that must be
-- safe when optional tables/functions are absent on a fresh or partially
-- reconciled environment.
DO $$
BEGIN
  IF to_regclass('public.bank_transactions') IS NOT NULL THEN
    DROP POLICY IF EXISTS bank_transactions_member_manage ON public.bank_transactions;
    CREATE POLICY bank_transactions_member_manage
      ON public.bank_transactions
      FOR ALL TO authenticated
      USING (bank_account_id IN (SELECT b.id FROM public.bank_accounts b WHERE b.business_id IN (SELECT s.business_id FROM public.get_current_staff() s)))
      WITH CHECK (bank_account_id IN (SELECT b.id FROM public.bank_accounts b WHERE b.business_id IN (SELECT s.business_id FROM public.get_current_staff() s)));
  END IF;
END $$;

DO $$
BEGIN
  IF to_regclass('public.api_keys') IS NOT NULL THEN
    DROP POLICY IF EXISTS api_keys_owner_manage ON public.api_keys;
    CREATE POLICY api_keys_owner_manage ON public.api_keys FOR ALL TO authenticated
      USING (business_id IN (SELECT s.business_id FROM public.get_current_staff() s WHERE s.role='owner'))
      WITH CHECK (business_id IN (SELECT s.business_id FROM public.get_current_staff() s WHERE s.role='owner'));
  END IF;
  IF to_regclass('public.business_entitlements') IS NOT NULL THEN
    DROP POLICY IF EXISTS business_entitlements_member_manage ON public.business_entitlements;
    DROP POLICY IF EXISTS business_entitlements_member_read ON public.business_entitlements;
DROP POLICY IF EXISTS business_entitlements_member_manage ON public.business_entitlements;
        CREATE POLICY business_entitlements_member_manage ON public.business_entitlements FOR ALL TO authenticated
      USING (business_id IN (SELECT s.business_id FROM public.staff s WHERE s.user_id=auth.uid() AND s.role IN ('owner','admin')))
      WITH CHECK (business_id IN (SELECT s.business_id FROM public.staff s WHERE s.user_id=auth.uid() AND s.role IN ('owner','admin')));
DROP POLICY IF EXISTS business_entitlements_member_read ON public.business_entitlements;
        CREATE POLICY business_entitlements_member_read ON public.business_entitlements FOR SELECT TO authenticated
      USING (business_id IN (SELECT s.business_id FROM public.staff s WHERE s.user_id=auth.uid()));
  END IF;
  IF to_regclass('public.payments') IS NOT NULL THEN
    DROP POLICY IF EXISTS payments_member_manage ON public.payments;
    DROP POLICY IF EXISTS payments_member_read ON public.payments;
DROP POLICY IF EXISTS payments_member_manage ON public.payments;
        CREATE POLICY payments_member_manage ON public.payments FOR ALL TO authenticated
      USING (business_id IN (SELECT s.business_id FROM public.get_current_staff() s WHERE s.role IN ('owner','manager')))
      WITH CHECK (business_id IN (SELECT s.business_id FROM public.get_current_staff() s WHERE s.role IN ('owner','manager')));
DROP POLICY IF EXISTS payments_member_read ON public.payments;
        CREATE POLICY payments_member_read ON public.payments FOR SELECT TO authenticated
      USING (business_id IN (SELECT s.business_id FROM public.get_current_staff() s));
  END IF;
END $$;

DO $$
BEGIN
  IF to_regprocedure('public.check_auth_rate_limit(text,text,integer,integer,integer)') IS NOT NULL THEN
    GRANT EXECUTE ON FUNCTION public.check_auth_rate_limit(text,text,integer,integer,integer) TO anon, authenticated;
  END IF;
  IF to_regprocedure('public.record_auth_failure(text,text,integer,integer,integer)') IS NOT NULL THEN
    GRANT EXECUTE ON FUNCTION public.record_auth_failure(text,text,integer,integer,integer) TO anon, authenticated;
  END IF;
  IF to_regprocedure('public.reset_auth_rate_limit(text,text)') IS NOT NULL THEN
    GRANT EXECUTE ON FUNCTION public.reset_auth_rate_limit(text,text) TO authenticated;
  END IF;
END $$;
