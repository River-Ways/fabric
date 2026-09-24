-- Internal helpers must not be callable through the authenticated REST RPC surface.
REVOKE EXECUTE ON FUNCTION public.reset_auth_rate_limit(text,text) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.handler_global_business_event(uuid) FROM PUBLIC, anon, authenticated;
