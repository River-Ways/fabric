-- Make the cost governor tell the truth.
--
-- Measured on the live database (2026-12-02, read-only): both cost_governor
-- overloads are stubs. Their entire body checks membership and returns
--
--   {"authorized": true, "status": "ok", "actions": []}
--
-- unconditionally. The real governor declared in 20260824170000_cost_governor.sql
-- (cost_governor_limits, customer_cost_ledger, provider_cost_catalog,
-- provider_module_map, usage_meter_monthly and four helper functions) was never
-- applied. A caller therefore cannot distinguish "costs are governed and within
-- limits" from "nothing is implemented".
--
-- This does not implement a governor. It makes the absence explicit, so that a
-- surface reading `status` reports "not measured" rather than a false all-clear.
-- The shape stays compatible: `authorized`, `status`, `actions`, `limits`,
-- `ledger` are all still present, and the membership guard is unchanged.
--
-- The deterministic Copilot (ask-avenize) calls no paid provider, so there is no
-- per-token spend to govern today; the 100/day cap is enforced in the edge
-- function. A real governor is only worth building if metered infrastructure
-- cost exists to govern. Until then, "not_implemented" is the honest answer.

BEGIN;

CREATE OR REPLACE FUNCTION public.cost_governor(p_business_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
AS $fn$
BEGIN
  IF p_business_id IS NULL THEN
    RETURN jsonb_build_object('authorized', false);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.get_current_staff() s
    WHERE s.business_id = p_business_id
  ) THEN
    RETURN jsonb_build_object('authorized', false);
  END IF;

  RETURN jsonb_build_object(
    'authorized', true,
    'status', 'not_implemented',
    'actions', '[]'::jsonb,
    'limits', '[]'::jsonb,
    'ledger', '[]'::jsonb,
    'note', 'Cost governance is not implemented on this database. No limit is being evaluated, so no result here is evidence that spend is within budget.'
  );
END
$fn$;

CREATE OR REPLACE FUNCTION public.cost_governor()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
AS $fn$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() LIMIT 1) THEN
    RETURN jsonb_build_object('authorized', false);
  END IF;

  RETURN jsonb_build_object(
    'authorized', true,
    'status', 'not_implemented',
    'actions', '[]'::jsonb,
    'limits', '[]'::jsonb,
    'ledger', '[]'::jsonb,
    'note', 'Cost governance is not implemented on this database. No limit is being evaluated, so no result here is evidence that spend is within budget.'
  );
END
$fn$;

COMMIT;
