-- Keep open findings aligned with current contract severity metadata.
-- A rule escalation must not leave an existing open finding downgraded.
create or replace function public.run_integrity_scan()
returns table(rule_key text, status text, object_type text, object_name text, evidence jsonb)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
#variable_conflict use_column
declare
  r record;
  v_status text;
  v_kind text;
  v_name text;
  v_finding uuid;
  v_evidence jsonb;
begin
  if not public.is_platform_admin() then
    raise exception 'Platform admin required' using errcode = '42501';
  end if;

  for r in select * from public.integrity_rules where is_active loop
    v_kind := coalesce(r.contract ->> 'object_type', '');
    v_name := r.contract ->> 'object_name';

    if v_kind = 'function' then
      v_status := public.contract_function_status(v_name, r.contract -> 'signatures');
    elsif v_kind in ('table', 'view') then
      v_status := case when to_regclass('public.' || v_name) is not null then 'healthy' else 'missing' end;
    elsif v_kind = 'bucket' then
      v_status := case
        when to_regclass('storage.buckets') is null then 'registered'
        when exists (select 1 from storage.buckets b where b.name = v_name) then 'healthy'
        else 'missing'
      end;
    else
      v_status := 'registered';
    end if;

    if v_status in ('healthy', 'registered') then
      update public.integrity_findings f
         set status = 'resolved',
             resolved_at = coalesce(f.resolved_at, now()),
             last_seen_at = now()
       where f.rule_key = r.rule_key
         and f.object_name is not distinct from v_name
         and f.status in ('open', 'failed', 'repairing');
      return query select r.rule_key, v_status, nullif(v_kind, ''), v_name,
        jsonb_build_object('exists', true, 'status', v_status);
    else
      v_evidence := jsonb_build_object(
        'exists', v_status <> 'missing',
        'status', v_status,
        'auto_repair', r.auto_repair,
        'repair_action', r.repair_action,
        'defined_in', r.contract ->> 'defined_in',
        'remediation', case
          when r.repair_action = 'security_repair_required'
            then 'SECURITY_REPAIR_REQUIRED: apply the canonical migration manually after review: ' || coalesce(r.contract ->> 'defined_in', 'unknown')
          else 'Apply the canonical migration: ' || coalesce(r.contract ->> 'defined_in', 'unknown')
        end
      );
      insert into public.integrity_findings(rule_key, object_type, object_name, status, severity, evidence)
      values (r.rule_key, v_kind, v_name, 'open', r.severity, v_evidence)
      on conflict (rule_key, object_type, object_name, status) where business_id is null do update
        set last_seen_at = now(), severity = excluded.severity, evidence = excluded.evidence
      returning id into v_finding;
      return query select r.rule_key, v_status, nullif(v_kind, ''), v_name,
        v_evidence || jsonb_build_object('finding_id', v_finding);
    end if;
  end loop;

  -- Resolve findings whose rule left the contract (object dropped from the
  -- canonical chain) so stale findings can never linger open.
  update public.integrity_findings f
     set status = 'resolved',
         resolved_at = coalesce(f.resolved_at, now()),
         last_seen_at = now()
   where f.status in ('open', 'failed', 'repairing')
     and not exists (select 1 from public.integrity_rules ir
                      where ir.rule_key = f.rule_key and ir.is_active);
end;
$$;

revoke all on function public.run_integrity_scan() from public, anon;
grant execute on function public.run_integrity_scan() to authenticated, service_role;
