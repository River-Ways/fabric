-- Harden the registry RPC against mutable search_path resolution.
ALTER FUNCTION public.bootstrap_default_ai_agents(UUID) SET search_path = public;
