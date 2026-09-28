-- Harden newly introduced growth/market RPCs against mutable search_path resolution.
-- These functions are SECURITY INVOKER, but explicit schema resolution is still required
-- by the production security contract.
alter function public.market_voice_overview(uuid, integer)
  set search_path = public, private, pg_temp;

alter function public.growth_unit_economics(uuid, integer)
  set search_path = public, private, pg_temp;
