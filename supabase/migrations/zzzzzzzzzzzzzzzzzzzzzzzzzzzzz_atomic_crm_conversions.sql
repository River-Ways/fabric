-- Atomic CRM conversion boundaries.
-- Both operations run as one PostgreSQL transaction and enforce active tenant membership.
BEGIN;

CREATE OR REPLACE FUNCTION public.convert_lead_to_contact(
  p_lead_id uuid,
  p_business_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_contact public.contacts%ROWTYPE;
  v_lead public.leads%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  ) THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_lead
  FROM public.leads
  WHERE id = p_lead_id AND business_id = p_business_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'lead not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_contact
  FROM public.contacts
  WHERE business_id = p_business_id AND lead_id = p_lead_id
  ORDER BY created_at, id
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND THEN
    INSERT INTO public.contacts (
      business_id, name, full_name, email, phone, company, source, lead_id, notes
    ) VALUES (
      p_business_id,
      v_lead.full_name,
      v_lead.full_name,
      v_lead.email,
      v_lead.phone,
      v_lead.company_name,
      COALESCE(NULLIF(v_lead.source, ''), 'website'),
      v_lead.id,
      v_lead.message
    )
    RETURNING * INTO v_contact;
  END IF;

  UPDATE public.leads
  SET status = 'converted',
      converted_at = COALESCE(converted_at, now())
  WHERE id = p_lead_id AND business_id = p_business_id;

  RETURN jsonb_build_object('contact', to_jsonb(v_contact));
END;
$function$;

REVOKE ALL ON FUNCTION public.convert_lead_to_contact(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.convert_lead_to_contact(uuid, uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_deal_with_contact(
  p_business_id uuid,
  p_title text,
  p_contact_name text,
  p_contact_email text DEFAULT NULL,
  p_contact_phone text DEFAULT NULL,
  p_value numeric DEFAULT 0,
  p_stage text DEFAULT 'active',
  p_probability integer DEFAULT 50,
  p_notes text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_contact public.contacts%ROWTYPE;
  v_deal public.deals%ROWTYPE;
  v_email text := lower(btrim(COALESCE(p_contact_email, '')));
  v_name text := btrim(COALESCE(p_contact_name, ''));
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  ) THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE = '42501';
  END IF;

  IF length(btrim(COALESCE(p_title, ''))) NOT BETWEEN 1 AND 300
     OR length(v_name) NOT BETWEEN 1 AND 200
     OR length(v_email) > 254
     OR (v_email <> '' AND v_email !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$')
     OR COALESCE(p_value, 0) < 0
     OR COALESCE(p_probability, 50) NOT BETWEEN 0 AND 100
  THEN
    RAISE EXCEPTION 'invalid deal details' USING ERRCODE = '22023';
  END IF;

  -- Serialize contact resolution for the same business and identifier. Without
  -- this lock, two concurrent requests could both observe no contact and create
  -- duplicate rows before either inserts its deal.
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_business_id::text || ':' || COALESCE(NULLIF(v_email, ''), 'name:' || lower(v_name)), 0
  ));

  -- Email is the stable identifier. Name-only matching is allowed only when
  -- it resolves to exactly one contact, never an arbitrary duplicate.
  IF v_email <> '' THEN
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id AND lower(email) = v_email
    ORDER BY created_at, id
    LIMIT 1
    FOR UPDATE;
  ELSE
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id
      AND lower(COALESCE(full_name, name)) = lower(v_name)
      AND (SELECT count(*) FROM public.contacts c
           WHERE c.business_id = p_business_id
             AND lower(COALESCE(c.full_name, c.name)) = lower(v_name)) = 1
    LIMIT 1
    FOR UPDATE;
  END IF;

  IF NOT FOUND THEN
    INSERT INTO public.contacts (business_id, name, full_name, email, phone)
    VALUES (
      p_business_id, v_name, v_name,
      NULLIF(v_email, ''),
      NULLIF(btrim(COALESCE(p_contact_phone, '')), '')
    )
    RETURNING * INTO v_contact;
  END IF;

  INSERT INTO public.deals (
    business_id, title, contact_name, contact_email, contact_phone,
    contact_id, stage, value, probability, notes
  ) VALUES (
    p_business_id, btrim(p_title), v_name, NULLIF(v_email, ''),
    NULLIF(btrim(COALESCE(p_contact_phone, '')), ''),
    v_contact.id, COALESCE(NULLIF(p_stage, ''), 'active'),
    COALESCE(p_value, 0), COALESCE(p_probability, 50), NULLIF(btrim(COALESCE(p_notes, '')), '')
  )
  RETURNING * INTO v_deal;

  RETURN jsonb_build_object('deal', to_jsonb(v_deal), 'contact', to_jsonb(v_contact));
END;
$function$;

REVOKE ALL ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  TO authenticated;

COMMIT;)
     OR COALESCE(p_value, 0) < 0
     OR COALESCE(p_probability, 50) NOT BETWEEN 0 AND 100
  THEN
    RAISE EXCEPTION 'invalid deal details' USING ERRCODE = '22023';
  END IF;

  -- Serialize contact resolution for the same business and identifier. Without
  -- this lock, two concurrent requests could both observe no contact and create
  -- duplicate rows before either inserts its deal.
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_business_id::text || ':' || COALESCE(NULLIF(v_email, ''), 'name:' || lower(v_name)), 0
  ));

  -- Email is the stable identifier. Name-only matching is allowed only when
  -- it resolves to exactly one contact, never an arbitrary duplicate.
  IF v_email <> '' THEN
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id AND lower(email) = v_email
    ORDER BY created_at, id
    LIMIT 1
    FOR UPDATE;
  ELSE
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id
      AND lower(COALESCE(full_name, name)) = lower(v_name)
      AND (SELECT count(*) FROM public.contacts c
           WHERE c.business_id = p_business_id
             AND lower(COALESCE(c.full_name, c.name)) = lower(v_name)) = 1
    LIMIT 1
    FOR UPDATE;
  END IF;

  IF NOT FOUND THEN
    INSERT INTO public.contacts (business_id, name, full_name, email, phone)
    VALUES (
      p_business_id, v_name, v_name,
      NULLIF(v_email, ''),
      NULLIF(btrim(COALESCE(p_contact_phone, '')), '')
    )
    RETURNING * INTO v_contact;
  END IF;

  INSERT INTO public.deals (
    business_id, title, contact_name, contact_email, contact_phone,
    contact_id, stage, value, probability, notes
  ) VALUES (
    p_business_id, btrim(p_title), v_name, NULLIF(v_email, ''),
    NULLIF(btrim(COALESCE(p_contact_phone, '')), ''),
    v_contact.id, COALESCE(NULLIF(p_stage, ''), 'active'),
    COALESCE(p_value, 0), COALESCE(p_probability, 50), NULLIF(btrim(COALESCE(p_notes, '')), '')
  )
  RETURNING * INTO v_deal;

  RETURN jsonb_build_object('deal', to_jsonb(v_deal), 'contact', to_jsonb(v_contact));
END;
$function$;

REVOKE ALL ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  TO authenticated;

COMMIT;)
     OR COALESCE(p_value, 0) < 0
     OR COALESCE(p_probability, 50) NOT BETWEEN 0 AND 100
  THEN
    RAISE EXCEPTION 'invalid deal details' USING ERRCODE = '22023';
  END IF;

  -- Serialize contact resolution for the same business and identifier. Without
  -- this lock, two concurrent requests could both observe no contact and create
  -- duplicate rows before either inserts its deal.
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_business_id::text || ':' || COALESCE(NULLIF(v_email, ''), 'name:' || lower(v_name)), 0
  ));

  -- Email is the stable identifier. Name-only matching is allowed only when
  -- it resolves to exactly one contact, never an arbitrary duplicate.
  IF v_email <> '' THEN
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id AND lower(email) = v_email
    ORDER BY created_at, id
    LIMIT 1
    FOR UPDATE;
  ELSE
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id
      AND lower(COALESCE(full_name, name)) = lower(v_name)
      AND (SELECT count(*) FROM public.contacts c
           WHERE c.business_id = p_business_id
             AND lower(COALESCE(c.full_name, c.name)) = lower(v_name)) = 1
    LIMIT 1
    FOR UPDATE;
  END IF;

  IF NOT FOUND THEN
    INSERT INTO public.contacts (business_id, name, full_name, email, phone)
    VALUES (
      p_business_id, v_name, v_name,
      NULLIF(v_email, ''),
      NULLIF(btrim(COALESCE(p_contact_phone, '')), '')
    )
    RETURNING * INTO v_contact;
  END IF;

  INSERT INTO public.deals (
    business_id, title, contact_name, contact_email, contact_phone,
    contact_id, stage, value, probability, notes
  ) VALUES (
    p_business_id, btrim(p_title), v_name, NULLIF(v_email, ''),
    NULLIF(btrim(COALESCE(p_contact_phone, '')), ''),
    v_contact.id, COALESCE(NULLIF(p_stage, ''), 'active'),
    COALESCE(p_value, 0), COALESCE(p_probability, 50), NULLIF(btrim(COALESCE(p_notes, '')), '')
  )
  RETURNING * INTO v_deal;

  RETURN jsonb_build_object('deal', to_jsonb(v_deal), 'contact', to_jsonb(v_contact));
END;
$function$;

REVOKE ALL ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  TO authenticated;

COMMIT;)
     OR COALESCE(p_value, 0) < 0
     OR COALESCE(p_probability, 50) NOT BETWEEN 0 AND 100
  THEN
    RAISE EXCEPTION 'invalid deal details' USING ERRCODE = '22023';
  END IF;

  -- Serialize contact resolution for the same business and identifier. Without
  -- this lock, two concurrent requests could both observe no contact and create
  -- duplicate rows before either inserts its deal.
  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_business_id::text || ':' || COALESCE(NULLIF(v_email, ''), 'name:' || lower(v_name)), 0
  ));

  -- Email is the stable identifier. Name-only matching is allowed only when
  -- it resolves to exactly one contact, never an arbitrary duplicate.
  IF v_email <> '' THEN
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id AND lower(email) = v_email
    ORDER BY created_at, id
    LIMIT 1
    FOR UPDATE;
  ELSE
    SELECT * INTO v_contact
    FROM public.contacts
    WHERE business_id = p_business_id
      AND lower(COALESCE(full_name, name)) = lower(v_name)
      AND (SELECT count(*) FROM public.contacts c
           WHERE c.business_id = p_business_id
             AND lower(COALESCE(c.full_name, c.name)) = lower(v_name)) = 1
    LIMIT 1
    FOR UPDATE;
  END IF;

  IF NOT FOUND THEN
    INSERT INTO public.contacts (business_id, name, full_name, email, phone)
    VALUES (
      p_business_id, v_name, v_name,
      NULLIF(v_email, ''),
      NULLIF(btrim(COALESCE(p_contact_phone, '')), '')
    )
    RETURNING * INTO v_contact;
  END IF;

  INSERT INTO public.deals (
    business_id, title, contact_name, contact_email, contact_phone,
    contact_id, stage, value, probability, notes
  ) VALUES (
    p_business_id, btrim(p_title), v_name, NULLIF(v_email, ''),
    NULLIF(btrim(COALESCE(p_contact_phone, '')), ''),
    v_contact.id, COALESCE(NULLIF(p_stage, ''), 'active'),
    COALESCE(p_value, 0), COALESCE(p_probability, 50), NULLIF(btrim(COALESCE(p_notes, '')), '')
  )
  RETURNING * INTO v_deal;

  RETURN jsonb_build_object('deal', to_jsonb(v_deal), 'contact', to_jsonb(v_contact));
END;
$function$;

REVOKE ALL ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_deal_with_contact(uuid, text, text, text, text, numeric, text, integer, text)
  TO authenticated;

COMMIT;