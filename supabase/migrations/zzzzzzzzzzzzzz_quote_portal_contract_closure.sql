-- Restore the public quote portal contract after production drifted to
-- returning the entire quotes composite row and a mismatched response signature.
-- Public access is intentional only through an unguessable, expiring share token;
-- never expose quote.access_token, client email/address, internal IDs or assignment data.
DROP FUNCTION IF EXISTS public.get_quote_by_token(text);
DROP FUNCTION IF EXISTS public.respond_to_quote(text,text);
DROP FUNCTION IF EXISTS public.respond_to_quote(text,boolean);

CREATE FUNCTION public.get_quote_by_token(p_token TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  q public.quotes%ROWTYPE;
  v_status TEXT;
  v_business_name TEXT;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN NULL;
  END IF;

  SELECT * INTO q
  FROM public.quotes
  WHERE access_token = p_token
    AND (expires_at IS NULL OR expires_at > NOW())
  LIMIT 1;

  IF NOT FOUND OR q.status = 'draft' THEN
    RETURN NULL;
  END IF;

  v_status := q.status;
  IF q.status IN ('sent', 'viewed') AND q.valid_until IS NOT NULL AND q.valid_until <= NOW() THEN
    v_status := 'expired';
  ELSIF q.status = 'sent' THEN
    UPDATE public.quotes
    SET status = 'viewed', updated_at = NOW()
    WHERE id = q.id AND status = 'sent';
    IF FOUND THEN v_status := 'viewed'; END IF;
  END IF;

  SELECT b.name INTO v_business_name
  FROM public.businesses b WHERE b.id = q.business_id;

  RETURN jsonb_build_object(
    'id', q.id,
    'title', q.title,
    'items', q.items,
    'subtotal', q.subtotal,
    'vat_amount', q.vat_amount,
    'total', q.total,
    'status', v_status,
    'valid_until', q.valid_until,
    'business_name', v_business_name
  );
END;
$function$;

CREATE FUNCTION public.respond_to_quote(p_token TEXT, p_accept BOOLEAN)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  q public.quotes%ROWTYPE;
  v_status TEXT;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN FALSE;
  END IF;

  SELECT * INTO q
  FROM public.quotes
  WHERE access_token = p_token
    AND (expires_at IS NULL OR expires_at > NOW())
  FOR UPDATE;

  IF NOT FOUND OR q.status = 'draft' THEN
    RETURN FALSE;
  END IF;

  IF q.status IN ('accepted', 'rejected', 'converted', 'expired') THEN
    RETURN FALSE;
  END IF;

  IF q.status NOT IN ('sent', 'viewed') THEN
    RETURN FALSE;
  END IF;

  IF q.valid_until IS NOT NULL AND q.valid_until <= NOW() THEN
    RETURN FALSE;
  END IF;

  UPDATE public.quotes
  SET status = CASE WHEN p_accept THEN 'accepted' ELSE 'rejected' END,
      updated_at = NOW()
  WHERE id = q.id AND status IN ('sent', 'viewed');

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  IF p_accept AND q.request_id IS NOT NULL THEN
    UPDATE public.lead_requests
    SET status = 'accepted', updated_at = NOW()
    WHERE id = q.request_id AND business_id = q.business_id;
  END IF;

  RETURN TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_quote_by_token(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.respond_to_quote(TEXT, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_quote_by_token(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.respond_to_quote(TEXT, BOOLEAN) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
