-- Repair the relationship graph writer after the tenant RPC injector.
--
-- The generic tenant guard is correct for ordinary browser-facing RPCs, but
-- link_entities is also called by trusted event-bus handlers with no user JWT.
-- Its authorization must preserve both paths: internal server execution is
-- allowed; browser execution requires active membership.
--
-- auth.role() is checked as well as auth.uid(): an authenticated session with
-- an empty/missing sub claim is still a browser session and must not fall
-- through to the internal path.

CREATE OR REPLACE FUNCTION public.link_entities(
  p_business_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_relationship text,
  p_target_type text,
  p_target_id uuid,
  p_origin text DEFAULT 'derived',
  p_confidence numeric DEFAULT NULL,
  p_metadata jsonb DEFAULT '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_role text := auth.role();
  v_claims text := nullif(current_setting('request.jwt.claims', true), '');
  v_is_browser boolean;
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION USING errcode = '22023', message = 'BUSINESS_ID_REQUIRED';
  END IF;

  v_is_browser := v_user_id IS NOT NULL
    OR v_role = 'authenticated'
    OR (v_claims IS NOT NULL AND v_role IS DISTINCT FROM 'service_role');

  IF v_is_browser THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = p_business_id
    ) THEN
      RETURN;
    END IF;
  ELSIF v_role IS NOT NULL AND v_role NOT IN ('service_role', 'postgres') THEN
    RAISE EXCEPTION USING errcode = '42501', message = 'NOT_AUTHORIZED';
  END IF;

  INSERT INTO public.entity_relationships AS existing (
    business_id, source_type, source_id,
    relationship, target_type, target_id,
    origin, confidence, metadata
  )
  VALUES (
    p_business_id, p_source_type, p_source_id,
    p_relationship, p_target_type, p_target_id,
    p_origin, p_confidence, coalesce(p_metadata, '{}'::jsonb)
  )
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO UPDATE SET
    metadata = EXCLUDED.metadata,
    confidence = coalesce(EXCLUDED.confidence, existing.confidence);
END;
$function$;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Create or update a relationship edge. Trusted internal server calls are allowed; browser callers require active business membership, including when the JWT has no sub claim.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure
  ) INTO v_definition;

  IF v_definition ILIKE '%assert_business_access%'
     OR v_definition NOT ILIKE '%auth.role%'
     OR v_definition NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'link_entities authorization repair failed its function-definition check';
  END IF;

  IF has_function_privilege('anon',
       'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated',
       'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('service_role',
       'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities authorization repair has incorrect execute grants';
  END IF;
END
$verify$;
