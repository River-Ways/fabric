-- Restore the intended authenticated admin-console path for payment investigation.
-- The function itself checks is_riverways_admin() before reading any payment rows.
-- Keep anon/public denied; authenticated callers that are not platform admins
-- receive {authorized:false} with no payment payload.
REVOKE ALL ON FUNCTION public.riverways_payment_investigation(text, text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_payment_investigation(text, text, integer) TO authenticated;

COMMENT ON FUNCTION public.riverways_payment_investigation(text, text, integer) IS
  'Application-facing Riverways admin payment investigation. Authenticated execute is intentional; is_riverways_admin() gates all returned payment data and non-admins receive no payload.';
