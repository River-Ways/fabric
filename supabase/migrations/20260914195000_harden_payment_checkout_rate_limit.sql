-- Defense-in-depth payment checkout rate limit.
-- The Edge Function already authenticates the caller and the provider flow is
-- server-controlled. This DB trigger prevents an abusive caller from creating
-- an unbounded stream of fresh checkout ledger rows even if the API layer is
-- bypassed or a future checkout entrypoint forgets its rate-limit call.

CREATE OR REPLACE FUNCTION public.enforce_subscription_checkout_rate_limit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_recent INTEGER;
BEGIN
  IF NEW.kind <> 'subscription_checkout' THEN
    RETURN NEW;
  END IF;

  -- Serialize concurrent checkout inserts for the same business so the
  -- count-and-reject decision cannot be bypassed by a burst of parallel calls.
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.business_id::text, 91731));

  SELECT count(*)
    INTO v_recent
  FROM public.payment_transactions
  WHERE business_id = NEW.business_id
    AND kind = 'subscription_checkout'
    AND created_at >= NOW() - INTERVAL '1 minute';

  IF v_recent >= 10 THEN
    RAISE EXCEPTION 'subscription checkout rate limit exceeded'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_payment_checkout_rate_limit ON public.payment_transactions;
CREATE TRIGGER trg_payment_checkout_rate_limit
  BEFORE INSERT ON public.payment_transactions
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_subscription_checkout_rate_limit();

REVOKE ALL ON FUNCTION public.enforce_subscription_checkout_rate_limit() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_subscription_checkout_rate_limit() TO service_role;
