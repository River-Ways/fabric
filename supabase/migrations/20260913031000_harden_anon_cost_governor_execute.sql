-- Avenize production security hardening
-- cost_governor is an internal authenticated application RPC. It performs
-- current-staff authorization and must not be exposed to anonymous callers.

revoke execute on function public.cost_governor() from public;
revoke execute on function public.cost_governor(uuid) from public;

grant execute on function public.cost_governor() to authenticated;
grant execute on function public.cost_governor(uuid) to authenticated;
