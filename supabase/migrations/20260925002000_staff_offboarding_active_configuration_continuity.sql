create or replace function public.reconcile_staff_offboarding_active_configuration()
returns trigger
language plpgsql
security definer
set search_path = public, extensions, auth, pg_temp
as $$
declare
  v_successor uuid;
  v_case_id uuid;
  v_count integer;
begin
  if old.is_active is distinct from false and new.is_active = false then
    select c.id, c.successor_staff_id
      into v_case_id, v_successor
    from public.staff_offboarding_cases c
    where c.staff_id = new.id
      and c.business_id = new.business_id
    order by c.effective_at desc, c.created_at desc
    limit 1;

    if v_case_id is not null and v_successor is not null then
      update public.workflows set owner_id = v_successor, updated_at = now()
       where owner_id = new.id and business_id = new.business_id and is_active = true;
      get diagnostics v_count = row_count;
      insert into public.staff_offboarding_items
        (case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
      values (v_case_id,new.business_id,new.id,v_successor,'workflows','owner_id',v_count,'reassigned');

      update public.departments set head_id = v_successor
       where head_id = new.id and business_id = new.business_id and coalesce(is_active,true) = true;
      get diagnostics v_count = row_count;
      insert into public.staff_offboarding_items
        (case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
      values (v_case_id,new.business_id,new.id,v_successor,'departments','head_id',v_count,'reassigned');

      update public.sla_policies set escalation_to = v_successor
       where escalation_to = new.id and business_id = new.business_id and coalesce(is_active,true) = true;
      get diagnostics v_count = row_count;
      insert into public.staff_offboarding_items
        (case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
      values (v_case_id,new.business_id,new.id,v_successor,'sla_policies','escalation_to',v_count,'reassigned');

      update public.approval_levels
         set approver_staff_ids = array_replace(approver_staff_ids,new.id,v_successor)
       where business_id = new.business_id
         and new.id = any(coalesce(approver_staff_ids, '{}'::uuid[]));
      get diagnostics v_count = row_count;
      insert into public.staff_offboarding_items
        (case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
      values (v_case_id,new.business_id,new.id,v_successor,'approval_levels','approver_staff_ids',v_count,'reassigned');

      update public.authority_graph
         set delegate_to = v_successor, updated_at = now()
       where delegate_to = new.id and business_id = new.business_id and coalesce(is_active,true) = true;
      get diagnostics v_count = row_count;
      insert into public.staff_offboarding_items
        (case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
      values (v_case_id,new.business_id,new.id,v_successor,'authority_graph','delegate_to',v_count,'reassigned');
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_staff_offboarding_active_configuration on public.staff;
create trigger trg_staff_offboarding_active_configuration
after update of is_active on public.staff
for each row
execute function public.reconcile_staff_offboarding_active_configuration();

revoke all on function public.reconcile_staff_offboarding_active_configuration() from public, anon, authenticated;
grant execute on function public.reconcile_staff_offboarding_active_configuration() to service_role;
