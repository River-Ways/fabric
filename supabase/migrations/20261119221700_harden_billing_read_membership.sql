-- Billing records contain subscription and payment details. An old permissive
-- policy checked user_id only. It continued to grant reads after a staff member
-- was deactivated. Replace it with the canonical active-membership resolver.

DROP POLICY IF EXISTS "Staff can read own business subscriptions" ON public.business_subscriptions;
DROP POLICY IF EXISTS business_subscriptions_select ON public.business_subscriptions;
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

CREATE OR REPLACE FUNCTION public.get_business_subscription(p_business_id uuid)
RETURNS public.business_subscriptions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_subscription public.business_subscriptions%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.get_current_staff() AS current_staff
    WHERE current_staff.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Business access denied' USING ERRCODE = '42501';
  END IF;

  SELECT *
  INTO v_subscription
  FROM public.business_subscriptions
  WHERE business_id = p_business_id
  ORDER BY created_at DESC
  LIMIT 1;

  RETURN v_subscription;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_business_subscription(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_business_subscription(uuid) TO authenticated, service_role;

DO $verify$
DECLARE
  v_policy_count integer;
  v_definition text;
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
    AND qual LIKE '%get_current_staff%';

  IF v_policy_count <> 3 THEN
    RAISE EXCEPTION 'All three billing read policies must use active staff membership';
  END IF;

  SELECT pg_get_functiondef('public.get_business_subscription(uuid)'::regprocedure)
    INTO v_definition;
  IF position('get_current_staff' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Subscription lookup must use active staff membership';
  END IF;

  IF has_function_privilege('anon', 'public.get_business_subscription(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous callers must not execute subscription lookup';
  END IF;
END;
$verify$;
