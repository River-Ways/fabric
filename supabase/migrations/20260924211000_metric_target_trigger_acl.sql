-- Trigger-only function: never expose it through PostgREST/RPC.
revoke all on function public.propagate_metric_target() from public, anon, authenticated;
