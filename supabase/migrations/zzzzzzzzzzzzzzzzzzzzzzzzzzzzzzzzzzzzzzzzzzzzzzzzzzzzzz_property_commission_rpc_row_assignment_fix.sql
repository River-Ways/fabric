-- Fix composite-row assignment in the property commission approval RPC.
-- SELECT pc (one composite-valued column) is not assignable to a %ROWTYPE
-- target as expanded columns; PostgreSQL attempts to coerce the composite text
-- into the first UUID field. SELECT pc.* preserves the row's typed columns.
-- Forward-only repair: retain the original migration and replace the function
-- definition after it in the canonical migration chain.

BEGIN;

CREATE OR REPLACE FUNCTION public.create_property_commission_approval(
  p_commission_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_commission public.property_commissions%ROWTYPE;
  v_approval_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required to submit a commission approval'
      USING ERRCODE = '42501';
  END IF;

  -- Resolve the actor against the commission's own tenant. A user may
  -- belong to more than one business; never choose an arbitrary staff row.
  SELECT pc.*
    INTO v_commission
  FROM public.property_commissions pc
  JOIN public.get_current_staff() cs
    ON cs.business_id = pc.business_id
  WHERE pc.id = p_commission_id
  FOR UPDATE OF pc;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Commission not found or caller is not a member of its business'
      USING ERRCODE = '42501';
  END IF;

  SELECT cs.id, cs.business_id
    INTO v_staff_id, v_business_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_commission.business_id
  ORDER BY cs.id
  LIMIT 1;

  IF v_staff_id IS NULL OR v_business_id IS NULL THEN
    RAISE EXCEPTION 'An active business membership is required'
      USING ERRCODE = '42501';
  END IF;

  IF v_commission.property_sale_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.property_sales ps
    WHERE ps.id = v_commission.property_sale_id
      AND ps.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Commission sale does not belong to the commission business'
      USING ERRCODE = '42501';
  END IF;

  IF v_commission.status <> 'pending_approval'
     OR v_commission.approval_id IS NOT NULL THEN
    RAISE EXCEPTION 'Commission is not eligible for a new approval request'
      USING ERRCODE = '55000';
  END IF;

  INSERT INTO public.approvals (
    business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, amount, description
  ) VALUES (
    v_business_id, 'property_commission', v_commission.id, v_staff_id,
    1, 1, 'pending', v_commission.gross_amount,
    'Property commission ' || v_commission.id::text
  )
  RETURNING id INTO v_approval_id;

  UPDATE public.property_commissions
  SET approval_id = v_approval_id, updated_at = now()
  WHERE id = v_commission.id
    AND business_id = v_business_id
    AND approval_id IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Commission approval link could not be committed'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_approval_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_property_commission_approval(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_property_commission_approval(uuid)
  TO authenticated;

COMMIT;
