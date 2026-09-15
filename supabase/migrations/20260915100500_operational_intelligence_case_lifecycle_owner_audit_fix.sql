-- Corrective owner-audit logic: preserve the prior owner before updating the case.
create or replace function public.transition_operational_intelligence_case(
  p_case_id uuid,
  p_status text default null,
  p_owner_user_id uuid default null,
  p_root_cause text default null,
  p_next_action text default null,
  p_outcome text default null,
  p_recovery_amount numeric default null,
  p_recovery_currency text default null,
  p_note text default null
)
returns public.operational_intelligence_cases
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_case public.operational_intelligence_cases;
  v_previous_status text;
  v_previous_owner uuid;
  v_action text;
  v_business_id uuid;
  v_actor uuid := auth.uid();
  v_owner uuid;
begin
  if v_actor is null then raise exception 'Authentication required'; end if;
  select * into v_case from public.operational_intelligence_cases where id = p_case_id for update;
  if not found then raise exception 'Operational intelligence case not found'; end if;
  if v_case.business_id <> (select business_id from public.get_current_staff()) then raise exception 'Case is outside the active business'; end if;
  v_previous_status := v_case.status;
  v_previous_owner := v_case.owner_user_id;
  v_business_id := v_case.business_id;
  v_owner := coalesce(p_owner_user_id, v_case.owner_user_id);
  if p_owner_user_id is not null and not exists (select 1 from public.staff s where s.business_id = v_business_id and s.user_id = p_owner_user_id) then raise exception 'Owner must be an active staff member of the business'; end if;
  if p_status is not null and p_status not in ('open','acknowledged','in_progress','resolved','dismissed') then raise exception 'Invalid case status'; end if;
  if p_recovery_amount is not null and p_recovery_amount < 0 then raise exception 'Recovery amount cannot be negative'; end if;
  update public.operational_intelligence_cases
  set status = coalesce(p_status, status), owner_user_id = v_owner,
      root_cause = coalesce(p_root_cause, root_cause), next_action = coalesce(p_next_action, next_action), outcome = coalesce(p_outcome, outcome),
      recovery_amount = coalesce(p_recovery_amount, recovery_amount), recovery_currency = coalesce(p_recovery_currency, recovery_currency),
      acknowledged_at = case when p_status = 'acknowledged' and acknowledged_at is null then now() else acknowledged_at end,
      started_at = case when p_status = 'in_progress' and started_at is null then now() else started_at end,
      outcome_at = case when p_status in ('resolved','dismissed') then coalesce(outcome_at, now()) else outcome_at end
  where id = p_case_id returning * into v_case;
  if p_status is not null and p_status <> v_previous_status then
    v_action := case p_status when 'acknowledged' then 'acknowledged' when 'in_progress' then 'started' when 'resolved' then 'resolved' when 'dismissed' then 'dismissed' when 'open' then 'reopened' else 'created' end;
    insert into public.operational_intelligence_case_actions (business_id, case_id, action_type, from_status, to_status, actor_user_id, owner_user_id, note, recovery_amount, recovery_currency)
    values (v_business_id, p_case_id, v_action, v_previous_status, p_status, v_actor, v_owner, p_note, p_recovery_amount, p_recovery_currency);
  end if;
  if p_owner_user_id is not null and p_owner_user_id is distinct from v_previous_owner then
    insert into public.operational_intelligence_case_actions (business_id, case_id, action_type, from_status, to_status, actor_user_id, owner_user_id, note)
    values (v_business_id, p_case_id, case when v_previous_owner is null then 'assigned' else 'reassigned' end, v_case.status, v_case.status, v_actor, v_owner, p_note);
  end if;
  if p_outcome is not null or p_recovery_amount is not null or p_note is not null then
    insert into public.operational_intelligence_case_actions (business_id, case_id, action_type, from_status, to_status, actor_user_id, owner_user_id, note, recovery_amount, recovery_currency, metadata)
    values (v_business_id, p_case_id, 'outcome_recorded', v_case.status, v_case.status, v_actor, v_owner, p_note, p_recovery_amount, p_recovery_currency, jsonb_build_object('outcome', p_outcome));
  end if;
  return v_case;
end;
$$;

grant execute on function public.transition_operational_intelligence_case(uuid,text,uuid,text,text,text,numeric,text,text) to authenticated;
