-- Keep plan entitlement changes behind the trusted billing/server boundary.
-- A business owner must not be able to grant a paid plan or attribute the grant
-- to another person by calling this SECURITY DEFINER RPC directly.
CREATE OR REPLACE FUNCTION public.grant_business_plan(
  p_business_id uuid,
  p_plan text,
  p_billing_cycle text,
  p_amount numeric DEFAULT NULL::numeric,
  p_source text DEFAULT 'manual'::text,
  p_paystack_reference text DEFAULT NULL::text,
  p_granted_by uuid DEFAULT NULL::uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_period_start timestamptz := NOW();
  v_period_end timestamptz;
  v_plan_record record;
  v_staff public.staff%ROWTYPE;
BEGIN
  -- The RPC is an internal billing operation, never a browser-owner operation.
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'Plan grants are restricted to the trusted billing service'
      USING ERRCODE = '42501';
  END IF;

  -- System grants cannot assert a human actor. The service identity is the actor.
  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND business_id = p_business_id
  LIMIT 1;

  IF p_granted_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Plan grant actor must be derived from the authenticated session'
      USING ERRCODE = '42501';
  END IF;

  IF NOT public.has_business_role(p_business_id, ARRAY['owner','admin']) THEN
    RAISE EXCEPTION 'Unauthorized billing context'
      USING ERRCODE = '42501';
  END IF;

  IF p_amount IS NULL THEN
    SELECT * INTO v_plan_record FROM public.plan_pricing WHERE plan = p_plan;
    IF FOUND THEN
      IF p_billing_cycle = 'yearly' THEN
        p_amount := v_plan_record.yearly_amount;
        v_period_end := v_period_start + INTERVAL '1 year';
      ELSE
        p_amount := v_plan_record.monthly_amount;
        v_period_end := v_period_start + INTERVAL '30 days';
      END IF;
    ELSE
      IF p_billing_cycle = 'yearly' THEN
        v_period_end := v_period_start + INTERVAL '1 year';
      ELSE
        v_period_end := v_period_start + INTERVAL '30 days';
      END IF;
    END IF;
  ELSE
    IF p_billing_cycle = 'yearly' THEN
      v_period_end := v_period_start + INTERVAL '1 year';
    ELSE
      v_period_end := v_period_start + INTERVAL '30 days';
    END IF;
  END IF;

  UPDATE public.businesses
  SET plan = p_plan,
      plan_expires_at = v_period_end,
      billing_cycle = p_billing_cycle,
      updated_at = NOW()
  WHERE id = p_business_id;

  INSERT INTO public.plan_payments (
    business_id, plan, billing_cycle, amount, currency, period_start,
    period_end, source, paystack_reference, granted_by
  ) VALUES (
    p_business_id, p_plan, p_billing_cycle, p_amount, 'NGN', v_period_start,
    v_period_end, p_source, p_paystack_reference, p_granted_by
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.grant_business_plan(uuid, text, text, numeric, text, text, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.grant_business_plan(uuid, text, text, numeric, text, text, uuid)
  TO service_role;

COMMENT ON FUNCTION public.grant_business_plan(uuid, text, text, numeric, text, text, uuid) IS
  'Internal billing operation. Service-role only; browser callers cannot grant entitlements. Human actor attribution must match the session-derived staff identity.';
