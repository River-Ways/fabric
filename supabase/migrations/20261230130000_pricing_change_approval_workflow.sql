-- Pricing & Revenue Management: internal price-change proposal and approval.
-- This migration deliberately DOES NOT publish prices or change checkout.
-- Only River Ways administrators may use the RPCs; direct client table access
-- is denied. Every transition and its audit record commit atomically.

-- Canonical USD resolver: match the public catalogue's founding/future rule.
-- This repairs the legacy resolver, which previously read only usd_monthly/yearly_cents
-- and could disagree with the prices displayed and validated by Paddle checkout.
CREATE OR REPLACE FUNCTION public.plan_price_usd_cents(
  p_plan_code text,
  p_billing_cycle text
) RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_price bigint;
BEGIN
  IF p_billing_cycle IS NULL OR p_billing_cycle NOT IN ('monthly', 'yearly') THEN
    RAISE EXCEPTION 'invalid billing cycle' USING ERRCODE = '22023';
  END IF;

  SELECT CASE
    WHEN t.founding_period_ends_at IS NOT NULL
      AND now() > t.founding_period_ends_at
      AND CASE WHEN p_billing_cycle = 'yearly'
        THEN t.usd_future_yearly_cents ELSE t.usd_future_monthly_cents END IS NOT NULL
    THEN CASE WHEN p_billing_cycle = 'yearly'
      THEN t.usd_future_yearly_cents ELSE t.usd_future_monthly_cents END
    ELSE CASE WHEN p_billing_cycle = 'yearly'
      THEN t.usd_founding_yearly_cents ELSE t.usd_founding_monthly_cents END
  END
  INTO v_price
  FROM public.pricing_tiers t
  WHERE t.plan_code = p_plan_code AND t.is_sellable = true;

  IF v_price IS NULL OR v_price <= 0 THEN
    RAISE EXCEPTION 'USD pricing is not configured for this plan' USING ERRCODE = '22023';
  END IF;

  RETURN v_price;
END;
$function$;

REVOKE ALL ON FUNCTION public.plan_price_usd_cents(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.plan_price_usd_cents(text, text) TO authenticated, service_role;

-- pricing_tiers is a public-read catalogue, not a client-writable table.
-- Targeted live/source inspection found no authenticated direct-write callers;
-- provider and checkout services use service-role reads and guarded RPCs.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE
  ON TABLE public.pricing_tiers
  FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.pricing_change_proposals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  plan_code text NOT NULL REFERENCES public.pricing_tiers(plan_code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  currency text NOT NULL CHECK (currency IN ('NGN', 'USD')),
  billing_cycle text NOT NULL CHECK (billing_cycle IN ('monthly', 'yearly')),
  current_amount_cents bigint NOT NULL CHECK (current_amount_cents > 0),
  proposed_amount_cents bigint NOT NULL CHECK (proposed_amount_cents > 0),
  rationale text NOT NULL CHECK (char_length(btrim(rationale)) >= 10),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  proposed_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  decided_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  decision_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz,
  CONSTRAINT pricing_change_proposals_decision_consistency CHECK (
    (status = 'pending' AND decided_by IS NULL AND decided_at IS NULL AND decision_reason IS NULL)
    OR
    (status IN ('approved', 'rejected') AND decided_by IS NOT NULL AND decided_at IS NOT NULL
      AND decision_reason IS NOT NULL AND char_length(btrim(decision_reason)) >= 10)
  ),
  CONSTRAINT pricing_change_proposals_amount_change CHECK (current_amount_cents <> proposed_amount_cents)
);

CREATE UNIQUE INDEX IF NOT EXISTS pricing_change_proposals_one_pending_idx
  ON public.pricing_change_proposals (plan_code, currency, billing_cycle)
  WHERE status = 'pending';

CREATE INDEX IF NOT EXISTS pricing_change_proposals_created_idx
  ON public.pricing_change_proposals (created_at DESC);

ALTER TABLE public.pricing_change_proposals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pricing_change_proposals FORCE ROW LEVEL SECURITY;

-- No direct table access from API roles. All access is through guarded RPCs.
REVOKE ALL ON TABLE public.pricing_change_proposals FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.propose_pricing_change(
  p_plan_code text,
  p_currency text,
  p_billing_cycle text,
  p_proposed_amount_cents bigint,
  p_rationale text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_current bigint;
  v_id uuid;
BEGIN
  IF v_actor IS NULL OR NOT public.is_riverways_admin(v_actor) THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;
  IF p_currency IS NULL OR p_currency NOT IN ('NGN', 'USD') OR p_billing_cycle IS NULL OR p_billing_cycle NOT IN ('monthly', 'yearly') THEN
    RAISE EXCEPTION 'unsupported currency or billing cycle' USING ERRCODE = '22023';
  END IF;
  IF p_proposed_amount_cents IS NULL OR p_proposed_amount_cents <= 0 THEN
    RAISE EXCEPTION 'proposed amount must be positive minor units' USING ERRCODE = '22023';
  END IF;
  IF p_rationale IS NULL OR char_length(btrim(p_rationale)) < 10 THEN
    RAISE EXCEPTION 'a rationale of at least 10 characters is required' USING ERRCODE = '22023';
  END IF;

  -- Lock the catalogue row, then use the same canonical resolvers as checkout.
  -- This avoids duplicating fallback and future-price behavior in governance.
  PERFORM 1
  FROM public.pricing_tiers t
  WHERE t.plan_code = p_plan_code AND t.is_sellable = true
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'sellable plan not found' USING ERRCODE = '22023';
  END IF;

  IF p_currency = 'NGN' THEN
    v_current := public.plan_price_cents(p_plan_code, p_billing_cycle)::bigint;
  ELSE
    v_current := public.plan_price_usd_cents(p_plan_code, p_billing_cycle);
  END IF;

  IF v_current IS NULL OR v_current <= 0 THEN
    RAISE EXCEPTION 'sellable plan or active price not found' USING ERRCODE = '22023';
  END IF;
  IF v_current = p_proposed_amount_cents THEN
    RAISE EXCEPTION 'proposed amount is unchanged' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.pricing_change_proposals
    (plan_code, currency, billing_cycle, current_amount_cents, proposed_amount_cents, rationale, proposed_by)
  VALUES
    (p_plan_code, p_currency, p_billing_cycle, v_current, p_proposed_amount_cents, btrim(p_rationale), v_actor)
  RETURNING id INTO v_id;

  PERFORM public.record_audit(
    'ADMIN', 'pricing.proposal.created', 'pricing_change_proposals/' || v_id::text,
    '{}'::jsonb,
    jsonb_build_object('plan_code', p_plan_code, 'currency', p_currency,
      'billing_cycle', p_billing_cycle, 'current_amount_cents', v_current,
      'proposed_amount_cents', p_proposed_amount_cents, 'status', 'pending'),
    'success', 'medium',
    jsonb_build_object('approval_required', true, 'independent_approver_required', true),
    jsonb_build_object('published', false)
  );
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.decide_pricing_change(
  p_proposal_id uuid,
  p_decision text,
  p_decision_reason text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_proposal public.pricing_change_proposals%ROWTYPE;
  v_current bigint;
BEGIN
  IF v_actor IS NULL OR NOT public.is_riverways_admin(v_actor) THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'decision must be approved or rejected' USING ERRCODE = '22023';
  END IF;
  IF p_decision_reason IS NULL OR char_length(btrim(p_decision_reason)) < 10 THEN
    RAISE EXCEPTION 'a decision reason of at least 10 characters is required' USING ERRCODE = '22023';
  END IF;

  -- Establish one lock order across proposal creation and decisions:
  -- pricing_tiers first, then pricing_change_proposals. This prevents a
  -- create-vs-approve deadlock around the one-pending-proposal unique index.
  SELECT plan_code INTO v_proposal.plan_code
  FROM public.pricing_change_proposals
  WHERE id = p_proposal_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'proposal not found' USING ERRCODE = 'P0002';
  END IF;

  PERFORM 1
  FROM public.pricing_tiers t
  WHERE t.plan_code = v_proposal.plan_code
  FOR UPDATE;

  SELECT * INTO v_proposal
  FROM public.pricing_change_proposals
  WHERE id = p_proposal_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'proposal not found' USING ERRCODE = 'P0002';
  END IF;
  IF v_proposal.status <> 'pending' THEN
    RAISE EXCEPTION 'proposal is no longer pending' USING ERRCODE = '55000';
  END IF;
  IF v_proposal.proposed_by = v_actor THEN
    RAISE EXCEPTION 'proposer cannot decide their own proposal' USING ERRCODE = '42501';
  END IF;

  IF p_decision = 'approved' THEN
    -- The catalogue row is already locked above; resolve using checkout's
    -- canonical function while that lock remains held.
    IF NOT EXISTS (
      SELECT 1 FROM public.pricing_tiers t
      WHERE t.plan_code = v_proposal.plan_code AND t.is_sellable = true
    ) THEN
      RAISE EXCEPTION 'proposal is stale; sellable plan is no longer available' USING ERRCODE = '40001';
    END IF;

    IF v_proposal.currency = 'NGN' THEN
      v_current := public.plan_price_cents(v_proposal.plan_code, v_proposal.billing_cycle)::bigint;
    ELSE
      v_current := public.plan_price_usd_cents(v_proposal.plan_code, v_proposal.billing_cycle);
    END IF;

    IF v_current IS DISTINCT FROM v_proposal.current_amount_cents THEN
      RAISE EXCEPTION 'proposal is stale; current catalogue price has changed' USING ERRCODE = '40001';
    END IF;
  END IF;

  UPDATE public.pricing_change_proposals
  SET status = p_decision,
      decided_by = v_actor,
      decided_at = now(),
      decision_reason = btrim(p_decision_reason)
  WHERE id = p_proposal_id;

  PERFORM public.record_audit(
    'ADMIN', 'pricing.proposal.' || p_decision, 'pricing_change_proposals/' || p_proposal_id::text,
    jsonb_build_object('status', 'pending', 'decided_by', NULL),
    jsonb_build_object('status', p_decision, 'decided_by', v_actor,
      'decision_reason', btrim(p_decision_reason), 'current_amount_cents', v_proposal.current_amount_cents,
      'proposed_amount_cents', v_proposal.proposed_amount_cents),
    'success', 'medium',
    jsonb_build_object('proposer_id', v_proposal.proposed_by, 'independent_approval', true),
    jsonb_build_object('published', false, 'catalogue_mutated', false)
  );
  RETURN p_proposal_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.list_pricing_change_proposals(p_limit integer DEFAULT 50)
RETURNS SETOF public.pricing_change_proposals
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_riverways_admin(auth.uid()) THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
    SELECT *
    FROM public.pricing_change_proposals
    ORDER BY created_at DESC
    LIMIT LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
END;
$function$;

REVOKE ALL ON FUNCTION public.propose_pricing_change(text, text, text, bigint, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.decide_pricing_change(uuid, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_pricing_change_proposals(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.propose_pricing_change(text, text, text, bigint, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_pricing_change(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_pricing_change_proposals(integer) TO authenticated;

COMMENT ON TABLE public.pricing_change_proposals IS
  'River Ways internal-only price-change proposal queue. Proposals and independent decisions are audited; approval does not publish or alter checkout prices.';
