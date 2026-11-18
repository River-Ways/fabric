-- Resolve every quick-capture attachment operation from its target row.
CREATE OR REPLACE FUNCTION public.finalize_capture_attachment(
  p_attachment_id uuid,
  p_size_bytes bigint DEFAULT NULL,
  p_width integer DEFAULT NULL,
  p_height integer DEFAULT NULL,
  p_duration_seconds integer DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE v_attachment public.capture_attachments%ROWTYPE; v_staff public.staff%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RETURN false; END IF;
  SELECT * INTO v_attachment FROM public.capture_attachments WHERE id = p_attachment_id FOR UPDATE;
  IF v_attachment.id IS NULL OR v_attachment.status <> 'pending' THEN RETURN false; END IF;
  SELECT * INTO v_staff FROM public.staff s
   WHERE s.user_id = auth.uid() AND s.business_id = v_attachment.business_id
     AND s.id = v_attachment.staff_id
     AND s.is_active IS TRUE AND s.active IS TRUE
   LIMIT 1;
  IF v_staff.id IS NULL THEN RETURN false; END IF;
  UPDATE public.capture_attachments
     SET status='available',
         size_bytes=coalesce(p_size_bytes,size_bytes),
         width=coalesce(p_width,width),
         height=coalesce(p_height,height),
         duration_seconds=coalesce(p_duration_seconds,duration_seconds)
   WHERE id=p_attachment_id AND business_id=v_attachment.business_id AND status='pending';
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.generate_capture_attachment_url(p_attachment_id uuid)
RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE v_attachment public.capture_attachments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RETURN NULL; END IF;
  SELECT * INTO v_attachment FROM public.capture_attachments
   WHERE id=p_attachment_id AND status='available';
  IF v_attachment.id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.user_id=auth.uid() AND s.business_id=v_attachment.business_id
       AND s.is_active IS TRUE AND s.active IS TRUE
  ) THEN RETURN NULL; END IF;
  RETURN v_attachment.storage_path;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_capture_to_event(p_attachment_id uuid,p_event_id uuid)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE v_attachment public.capture_attachments%ROWTYPE; v_event_business uuid;
BEGIN
  IF auth.uid() IS NULL THEN RETURN false; END IF;
  SELECT * INTO v_attachment FROM public.capture_attachments WHERE id=p_attachment_id FOR UPDATE;
  IF v_attachment.id IS NULL THEN RETURN false; END IF;
  SELECT business_id INTO v_event_business FROM public.business_events WHERE id=p_event_id;
  IF v_event_business IS NULL OR v_event_business IS DISTINCT FROM v_attachment.business_id
     OR NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
       AND s.business_id=v_attachment.business_id AND s.is_active IS TRUE
       AND s.active IS TRUE) THEN RETURN false; END IF;
  UPDATE public.capture_attachments SET event_id=p_event_id
   WHERE id=p_attachment_id AND business_id=v_attachment.business_id;
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_capture_to_entity(
  p_attachment_id uuid,p_entity_type text,p_entity_id uuid
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE
  v_attachment public.capture_attachments%ROWTYPE;
  v_entity_exists boolean := false;
BEGIN
  IF auth.uid() IS NULL OR p_entity_id IS NULL THEN RETURN false; END IF;
  SELECT * INTO v_attachment FROM public.capture_attachments WHERE id=p_attachment_id FOR UPDATE;
  IF v_attachment.id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
      AND s.business_id=v_attachment.business_id AND s.is_active IS TRUE
      AND s.active IS TRUE
  ) THEN RETURN false; END IF;

  -- The original contract names deal, invoice and product. Resolve each
  -- against its owning table; never accept an arbitrary polymorphic ID.
  CASE p_entity_type
    WHEN 'deal' THEN
      SELECT EXISTS (SELECT 1 FROM public.deals d
        WHERE d.id=p_entity_id AND d.business_id=v_attachment.business_id)
        INTO v_entity_exists;
    WHEN 'invoice' THEN
      SELECT EXISTS (SELECT 1 FROM public.invoices i
        WHERE i.id=p_entity_id AND i.business_id=v_attachment.business_id)
        INTO v_entity_exists;
    WHEN 'product' THEN
      SELECT EXISTS (SELECT 1 FROM public.products p
        WHERE p.id=p_entity_id AND p.business_id=v_attachment.business_id)
        INTO v_entity_exists;
    ELSE
      RETURN false;
  END CASE;

  IF NOT v_entity_exists THEN RETURN false; END IF;
  UPDATE public.capture_attachments SET entity_type=p_entity_type,entity_id=p_entity_id
   WHERE id=p_attachment_id AND business_id=v_attachment.business_id;
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_capture_transcript(p_attachment_id uuid,p_transcript text)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE v_attachment public.capture_attachments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RETURN false; END IF;
  SELECT * INTO v_attachment FROM public.capture_attachments WHERE id=p_attachment_id FOR UPDATE;
  IF v_attachment.id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
      AND s.business_id=v_attachment.business_id AND s.is_active IS TRUE
      AND s.active IS TRUE
  ) THEN RETURN false; END IF;
  UPDATE public.capture_attachments SET transcript=p_transcript,transcript_status='completed'
   WHERE id=p_attachment_id AND business_id=v_attachment.business_id;
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_capture_ocr(p_attachment_id uuid,p_ocr jsonb)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE v_attachment public.capture_attachments%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RETURN false; END IF;
  SELECT * INTO v_attachment FROM public.capture_attachments WHERE id=p_attachment_id FOR UPDATE;
  IF v_attachment.id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
      AND s.business_id=v_attachment.business_id AND s.is_active IS TRUE
      AND s.active IS TRUE
  ) THEN RETURN false; END IF;
  UPDATE public.capture_attachments SET ocr=p_ocr,ocr_status='completed'
   WHERE id=p_attachment_id AND business_id=v_attachment.business_id;
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.list_capture_attachments(
  p_event_id uuid DEFAULT NULL,p_limit integer DEFAULT 50
) RETURNS SETOF public.capture_attachments
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE v_business_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_event_id IS NULL THEN RETURN; END IF;
  SELECT business_id INTO v_business_id FROM public.business_events WHERE id=p_event_id;
  IF v_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
      AND s.business_id=v_business_id AND s.is_active IS TRUE
      AND s.active IS TRUE
  ) THEN RETURN; END IF;
  RETURN QUERY SELECT ca.* FROM public.capture_attachments ca
    WHERE ca.business_id=v_business_id AND ca.event_id=p_event_id
    ORDER BY ca.created_at DESC LIMIT LEAST(GREATEST(coalesce(p_limit,50),1),200);
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_capture_attachment(p_attachment_id uuid)
RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public, pg_temp
AS $$
DECLARE v_attachment public.capture_attachments%ROWTYPE; v_path text;
BEGIN
  IF auth.uid() IS NULL THEN RETURN NULL; END IF;
  SELECT * INTO v_attachment FROM public.capture_attachments WHERE id=p_attachment_id FOR UPDATE;
  IF v_attachment.id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
      AND s.business_id=v_attachment.business_id AND s.is_active IS TRUE
      AND s.active IS TRUE
  ) THEN RETURN NULL; END IF;
  DELETE FROM public.capture_attachments
   WHERE id=p_attachment_id AND business_id=v_attachment.business_id
   RETURNING storage_path INTO v_path;
  RETURN v_path;
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_capture_attachment(uuid,bigint,integer,integer,integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.generate_capture_attachment_url(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.link_capture_to_event(uuid,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.link_capture_to_entity(uuid,text,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_capture_transcript(uuid,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_capture_ocr(uuid,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_capture_attachments(uuid,integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_capture_attachment(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_capture_attachment(uuid,bigint,integer,integer,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.generate_capture_attachment_url(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.link_capture_to_event(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.link_capture_to_entity(uuid,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_capture_transcript(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_capture_ocr(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_capture_attachments(uuid,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_capture_attachment(uuid) TO authenticated;
