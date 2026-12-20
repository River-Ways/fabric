-- Billing records (subscription, payment and invoice rows) are financial data.
-- 042_push_subscriptions.sql grants reads through
--   business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid())
-- which has no active-status predicate: an offboarded staff row keeps reading
-- every subscription, payment and invoice for that business. The canonical
-- resolver public.get_current_staff() already fails closed on is_active/active,
-- so the read policies are repointed at it here.
--
-- Restores the policy half of 012e810c (reverted at 4c2f8565). The RPC half is
-- not restored: zz_rpc_tenant_guards_closure.sql already guards
-- public.get_business_subscription with get_current_staff, and redefining it to
-- raise instead of returning NULL would change its contract, not close a gap.

DROP POLICY IF EXISTS "Staff can read own business subscriptions" ON public.business_subscriptions;
DROP POLICY IF EXISTS business_subscriptions_select ON public.business_subscriptions;
DROP POLICY IF EXISTS business_subscriptions_select_active_members ON public.business_subscriptions;
CREATE POLICY business_subscriptions_select_active_members
  ON public.business_subscriptions
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.business_id = business_subscriptions.business_id
    )
  );

DROP POLICY IF EXISTS "Staff can read own subscription payments" ON public.subscription_payments;
DROP POLICY IF EXISTS subscription_payments_select ON public.subscription_payments;
DROP POLICY IF EXISTS subscription_payments_select_active_members ON public.subscription_payments;
CREATE POLICY subscription_payments_select_active_members
  ON public.subscription_payments
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.business_id = subscription_payments.business_id
    )
  );

DROP POLICY IF EXISTS "Staff can read own invoices" ON public.subscription_invoices;
DROP POLICY IF EXISTS subscription_invoices_select ON public.subscription_invoices;
DROP POLICY IF EXISTS subscription_invoices_select_active_members ON public.subscription_invoices;
CREATE POLICY subscription_invoices_select_active_members
  ON public.subscription_invoices
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.business_id = subscription_invoices.business_id
    )
  );

DO $verify$
DECLARE
  v_policy_count integer;
BEGIN
  SELECT count(*) INTO v_policy_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('business_subscriptions', 'subscription_payments', 'subscription_invoices')
    AND policyname IN (
      'business_subscriptions_select_active_members',
      'subscription_payments_select_active_members',
      'subscription_invoices_select_active_members'
    )
    AND cmd = 'SELECT'
    AND roles = ARRAY['authenticated']::name[]
    AND permissive = 'PERMISSIVE'
    AND qual LIKE '%get_current_staff%';

  IF v_policy_count <> 3 THEN
    RAISE EXCEPTION 'All three billing read policies must use active staff membership';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('business_subscriptions', 'subscription_payments', 'subscription_invoices')
      AND policyname IN (
        'Staff can read own business subscriptions',
        'Staff can read own subscription payments',
        'Staff can read own invoices'
      )
  ) THEN
    RAISE EXCEPTION 'Legacy user_id-only billing read policies must be gone';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('business_subscriptions', 'subscription_payments', 'subscription_invoices')
      AND cmd IN ('SELECT', 'ALL')
      AND permissive = 'PERMISSIVE'
      AND ('public' = ANY(roles) OR 'anon' = ANY(roles) OR 'authenticated' = ANY(roles))
      AND policyname NOT IN (
        'business_subscriptions_select_active_members',
        'subscription_payments_select_active_members',
        'subscription_invoices_select_active_members'
      )
      -- Exempt only the existing public-role FOR ALL policy when both its
      -- USING and effective WITH CHECK remain restricted to the service-role
      -- JWT claim. A mention of service_role alone must not excuse OR true or
      -- an unrestricted write check.
      AND NOT (
        cmd = 'ALL'
        AND roles = ARRAY['public']::name[]
        AND COALESCE(qual, '') ILIKE '%auth.jwt()%'
        AND COALESCE(qual, '') ILIKE '%service_role%'
        AND COALESCE(qual, '') !~* '\\mOR\\M'
        AND (
          with_check IS NULL
          OR (
            with_check ILIKE '%auth.jwt()%'
            AND with_check ILIKE '%service_role%'
            AND with_check !~* '\\mOR\\M'
          )
        )
      )
  ) THEN
    RAISE EXCEPTION 'Unexpected permissive browser billing read policy remains';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname IN ('business_subscriptions', 'subscription_payments', 'subscription_invoices')
      AND c.relrowsecurity = false
  ) THEN
    RAISE EXCEPTION 'Row-level security must remain enabled on all billing tables';
  END IF;
END
$verify$;
