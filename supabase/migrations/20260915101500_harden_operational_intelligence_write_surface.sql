-- Operational Intelligence is read-only from the browser.
-- Case creation is event-driven; lifecycle changes go through tenant-bound RPCs.
revoke all on function public.handler_operational_intelligence_event(uuid) from public, anon, authenticated;
revoke insert, update, delete on public.operational_intelligence_cases from authenticated;
revoke insert, update, delete on public.operational_intelligence_case_actions from authenticated;
grant select on public.operational_intelligence_cases to authenticated;
grant select on public.operational_intelligence_case_actions to authenticated;
