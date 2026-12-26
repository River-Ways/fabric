-- Canonicalize subscription lifecycle links after retiring the unresolved
-- riverwayse.com legacy hostname. New lifecycle emails must point at the
-- production application host that is actually routed by Cloudflare.

BEGIN;

CREATE OR REPLACE FUNCTION public.queue_payment_lifecycle_email()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_recipient text;
  v_template text;
  v_amount text;
BEGIN
  IF new.status = old.status THEN
    RETURN new;
  END IF;
  IF new.status NOT IN ('success', 'failed') THEN
    RETURN new;
  END IF;

  v_template := CASE WHEN new.status = 'success' THEN 'payment_receipt' ELSE 'payment_failed' END;
  v_amount := coalesce(to_char(coalesce(new.amount_cents, 0) / 100.0, 'FM999,999,990.00') || ' ' || new.currency, new.currency);

  -- Prefer the initiating user; fall back to the business owner.
  SELECT s.email INTO v_recipient
    FROM public.staff s
   WHERE s.business_id = new.business_id AND s.user_id = new.user_id AND s.email IS NOT NULL
   LIMIT 1;
  IF v_recipient IS NULL THEN
    SELECT s.email INTO v_recipient
      FROM public.staff s
     WHERE s.business_id = new.business_id AND s.role = 'owner' AND s.active AND s.email IS NOT NULL
     ORDER BY s.created_at
     LIMIT 1;
  END IF;

  PERFORM public.queue_email(
    new.business_id,
    v_template,
    v_recipient,
    jsonb_build_object(
      'amount', v_amount,
      'plan_name', coalesce(new.plan_code, 'plan'),
      'billing_cycle', coalesce(new.billing_cycle, ''),
      'reference', new.provider_reference,
      'app_url', 'https://app.avenize.com/app/settings/subscription'
    ),
    new.user_id
  );
  RETURN new;
EXCEPTION WHEN OTHERS THEN
  RETURN new;
END;
$$;

CREATE OR REPLACE FUNCTION public.queue_subscription_lifecycle_email()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_recipient text;
  v_template text;
BEGIN
  IF tg_op = 'UPDATE' AND new.status IS NOT DISTINCT FROM old.status THEN
    RETURN new;
  END IF;
  IF new.status = 'active' THEN
    v_template := 'subscription_activated';
  ELSIF new.status IN ('cancelled', 'expired') THEN
    v_template := 'subscription_cancelled';
  ELSE
    RETURN new;
  END IF;

  SELECT s.email INTO v_recipient
    FROM public.staff s
   WHERE s.business_id = new.business_id AND s.role = 'owner' AND s.active AND s.email IS NOT NULL
   ORDER BY s.created_at
   LIMIT 1;

  PERFORM public.queue_email(
    new.business_id,
    v_template,
    v_recipient,
    jsonb_build_object(
      'plan_name', new.plan_name,
      'next_billing_date', coalesce(to_char(new.next_billing_date, 'YYYY-MM-DD'), '—'),
      'access_until', coalesce(to_char(new.next_billing_date, 'YYYY-MM-DD'), 'the end of the paid period'),
      'app_url', 'https://app.avenize.com/app/settings/subscription'
    ),
    null
  );
  RETURN new;
EXCEPTION WHEN OTHERS THEN
  RETURN new;
END;
$$;

COMMENT ON FUNCTION public.queue_payment_lifecycle_email()
  IS 'Queues payment lifecycle emails with the canonical app.avenize.com subscription URL.';
COMMENT ON FUNCTION public.queue_subscription_lifecycle_email()
  IS 'Queues subscription lifecycle emails with the canonical app.avenize.com subscription URL.';

COMMIT;
