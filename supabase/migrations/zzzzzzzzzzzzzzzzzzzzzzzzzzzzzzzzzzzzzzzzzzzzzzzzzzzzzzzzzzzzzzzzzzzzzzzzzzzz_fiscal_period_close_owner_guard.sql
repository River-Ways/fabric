-- Ads-gate security closure: fiscal-period close must be an explicit owner/admin action.
-- SECURITY INVOKER is intentional: RLS remains in force for the caller.
create or replace function public.avenize_close_fiscal_period(
  p_business_id uuid,
  p_period_id uuid
) returns boolean
language plpgsql
security invoker
set search_path = public, extensions, pg_temp
as $function$
declare
  v_actor uuid;
  v_period_start date;
  v_period_end date;
  v_period_status text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required to close a fiscal period';
  end if;

  select s.user_id
    into v_actor
  from public.staff s
  where s.user_id = auth.uid()
    and s.business_id = p_business_id
    and s.is_active is true
    and lower(s.role) in ('owner', 'admin')
  order by case lower(s.role) when 'owner' then 0 else 1 end
  limit 1;

  if v_actor is null then
    raise exception 'Fiscal period close requires an active owner or admin';
  end if;

  select fp.period_start, fp.period_end, fp.status
    into v_period_start, v_period_end, v_period_status
  from public.avenize_fiscal_periods fp
  where fp.id = p_period_id
    and fp.business_id = p_business_id
  for update;

  if not found then
    raise exception 'Fiscal period not found for this business';
  end if;

  if v_period_status = 'closed' then
    return false;
  end if;

  -- Posting validates balance at write time. Recheck persisted posted entries
  -- before close so later data corruption cannot be sealed into a closed period.
  if exists (
    select 1
    from public.journal_entries je
    left join public.journal_lines jl
      on jl.journal_entry_id = je.id
     and jl.business_id = je.business_id
    where je.business_id = p_business_id
      and je.date between v_period_start and v_period_end
      and je.status = 'posted'
    group by je.id
    having count(jl.id) < 2
        or coalesce(sum(jl.debit), 0) <> coalesce(sum(jl.credit), 0)
  ) then
    raise exception 'Cannot close fiscal period: posted journals are missing lines or are unbalanced';
  end if;

  update public.avenize_fiscal_periods
  set status = 'closed',
      closed_at = now(),
      closed_by = v_actor
  where id = p_period_id
    and business_id = p_business_id
    and status <> 'closed';

  return found;
end;
$function$;

revoke execute on function public.avenize_close_fiscal_period(uuid, uuid) from public, anon;
grant execute on function public.avenize_close_fiscal_period(uuid, uuid) to authenticated;
