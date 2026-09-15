-- Lifecycle RPCs require a signed-in tenant member.
revoke all on function public.transition_operational_intelligence_case(uuid,text,uuid,text,text,text,numeric,text,text) from public, anon;
revoke all on function public.set_operational_intelligence_case_owner(uuid,uuid) from public, anon;
grant execute on function public.transition_operational_intelligence_case(uuid,text,uuid,text,text,text,numeric,text,text) to authenticated;
grant execute on function public.set_operational_intelligence_case_owner(uuid,uuid) to authenticated;
