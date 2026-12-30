-- Short/null bearer tokens must be rejected before portal lookup or mutation.
-- Uses only deliberately invalid tokens and does not touch customer rows.
DO $$
DECLARE
  v_count bigint;
BEGIN
  IF public.accept_portal_invitation(NULL) IS NOT NULL
     OR public.accept_portal_invitation('short-token') IS NOT NULL THEN
    RAISE EXCEPTION 'Portal invitation acceptance must reject null/short tokens';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.verify_portal_session('short-token');
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Portal session verification must return no rows for a short token';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.verify_portal_session(NULL);
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Portal session verification must return no rows for a null token';
  END IF;
END;
$$;

SELECT 'PASS: public portal bearer-token minimum length enforced' AS result;
