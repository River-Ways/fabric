-- Internal RPC execute lockdown for catalog/integrity helpers.
--
-- These helpers are implementation details used only by privileged
-- SECURITY DEFINER scan functions. Direct client execution exposes internal
-- schema/function-existence information without serving a supported user flow.
-- Their SECURITY DEFINER callers execute as the owner and retain permission.

REVOKE EXECUTE ON FUNCTION public.contract_function_status(text, jsonb)
  FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.integrity_dependency_exists(uuid)
  FROM PUBLIC, anon, authenticated;

DO $assert$
BEGIN
  IF has_function_privilege('anon', 'public.contract_function_status(text,jsonb)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.contract_function_status(text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'contract_function_status remains directly executable by a client role';
  END IF;

  IF has_function_privilege('anon', 'public.integrity_dependency_exists(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.integrity_dependency_exists(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'integrity_dependency_exists remains directly executable by a client role';
  END IF;
END
$assert$;
