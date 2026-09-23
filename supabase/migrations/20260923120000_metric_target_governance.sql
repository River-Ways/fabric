-- ============================================================
-- Metric target governance — close the business-health dead end.
--
-- THE DEFECT THIS FIXES
--   `compute_business_health` scores a dimension only from metrics that carry
--   BOTH a current_value and a target_value (093, line 128). `kpi_metrics`
--   HAS a target_value column (019), but the governed engine
--   `refresh_business_metrics` is its only writer and does NOT write
--   target_value (absent from both its INSERT list and its ON CONFLICT
--   clause, in 086 and in the zz_ re-declaration).
--
--   The consequence is a dead end, not a load failure:
--     BusinessCommandCenter  always renders 'building the picture'
--     ExecutiveCockpit       always renders 'not yet available'
--     its prompt             "Set targets on your key metrics"
--     a surface to do so     DID NOT EXIST
--
-- WHAT THIS ADDS (additive only — no scoring semantics are altered)
--   1. set_metric_target()   owner/admin sets a target for a governed metric
--   2. clear_metric_target() removes it
--   3. list_metric_targets() what the user can set, with current state
--   4. propagate_metric_target() — BEFORE INSERT trigger so a newly computed
--      period inherits the target chosen for that metric. Without it each
--      monthly refresh would insert a target-less row and the score would
--      silently regress to NULL again.
--
-- TENANT SCOPING (this is the load-bearing part)
--   Every write takes an explicit p_business_id and authorises against a staff
--   row IN THAT BUSINESS with role owner/admin. Two failure modes this avoids:
--     * A role check that only asks "is this user an owner/admin *somewhere*"
--       then writes to whatever business row is returned first. An outsider
--       passing another tenant's id would be authorised, and a group owner
--       would write to a non-deterministic business.
--     * An unordered `limit 1` is not a resolution strategy; the caller's own
--       business is resolved with an explicit ORDER BY for determinism.
--
-- WHY IT UPDATES *ALL* PERIODS RATHER THAN ONE
--   The scoring loop LEFT JOINs kpi_metrics on (business_id, metric_key) with
--   NO period predicate, so the row it reads is whatever the planner returns.
--   Writing the target to every period for that metric makes the score
--   independent of which row is chosen. That is why this fix does not need to
--   re-declare compute_business_health at all — the safest possible change to
--   a scoring engine that feeds the business state machine.
--
-- A target is never inferred or defaulted (§21/§22): the user supplies it. A
-- null target keeps the metric honestly unscored rather than fabricating a
-- score, which is the behaviour the constitution requires.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Write a target for a governed metric.
-- ------------------------------------------------------------
create or replace function public.set_metric_target(
  p_metric_key text,
  p_target_value numeric,
  p_business_id uuid default null,
  p_target_date date default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_business uuid;
  v_staff_id uuid;
  v_rows integer := 0;
  v_target_date date;
begin
  if p_metric_key is null or length(btrim(p_metric_key)) = 0 then
    raise exception using errcode = '22023', message = 'METRIC_KEY_REQUIRED';
  end if;

  -- §21: a target must be a real positive number. Zero would make the engine's
  -- division guard skip the metric anyway, so reject it up front rather than
  -- silently accepting a value that scores nothing.
  if p_target_value is null or p_target_value <= 0 then
    raise exception using errcode = '22023', message = 'TARGET_MUST_BE_POSITIVE';
  end if;

  -- Resolve the business the caller means. When p_business_id is omitted, use
  -- the caller's own business — chosen by an explicit ORDER BY so the result
  -- is deterministic for a user who belongs to several.
  v_business := p_business_id;
  if v_business is null then
    select cs.business_id into v_business
      from public.get_current_staff() cs
     order by cs.id
     limit 1;
  end if;

  if v_business is null then
    raise exception using errcode = '42501', message = 'NOT_PERMITTED';
  end if;

  -- THE AUTHORISATION: an owner/admin staff row *in this business*. An outsider
  -- supplying another tenant's id matches no row and is denied.
  select s.id into v_staff_id
    from public.staff s
   where s.user_id = (select auth.uid())
     and s.business_id = v_business
     and s.role in ('owner', 'admin')
   limit 1;

  if v_staff_id is null then
    raise exception using errcode = '42501', message = 'NOT_PERMITTED';
  end if;

  if not exists (select 1 from public.metric_definitions d where d.key = p_metric_key) then
    raise exception using errcode = '22023', message = 'UNKNOWN_METRIC';
  end if;

  v_target_date := coalesce(p_target_date, current_date);

  -- Update every existing period so the score cannot depend on which row the
  -- scoring loop's LEFT JOIN happens to select.
  update public.kpi_metrics
     set target_value = p_target_value,
         target_date  = v_target_date
   where business_id = v_business
     and metric_key = p_metric_key;
  get diagnostics v_rows = row_count;

  -- No period computed yet (a brand-new business): create a target-only row so
  -- the choice is persisted and carried forward by the propagation trigger.
  if v_rows = 0 then
    insert into public.kpi_metrics (
      business_id, metric_key, name, category, unit,
      target_value, target_date, period_start, period_end,
      data_source, source_detail
    )
    select
      v_business, d.key, d.name, d.category, d.unit,
      p_target_value, v_target_date,
      date_trunc('month', current_date)::date,
      date_trunc('month', current_date)::date,
      d.sources::text,
      jsonb_build_object('target_only', true)
      from public.metric_definitions d
     where d.key = p_metric_key;
    v_rows := 1;
  end if;

  -- Deliberately does NOT call compute_business_health here.
  -- These functions run with `search_path = ''` (correct hardening for a
  -- SECURITY DEFINER function), and that setting is inherited by nested calls.
  -- compute_business_health references `health_metric_map` unqualified, so
  -- invoking it from here fails with "relation health_metric_map does not
  -- exist". The caller refreshes the score instead by invoking the compute RPC
  -- directly (search_path is default there), which is both simpler and avoids
  -- weakening this function's search_path.
  return jsonb_build_object(
    'ok', true,
    'business_id', v_business,
    'metric_key', p_metric_key,
    'target_value', p_target_value,
    'target_date', v_target_date,
    'rows_updated', v_rows
  );
end;
$$;

-- ------------------------------------------------------------
-- 2. Remove a target (the metric returns to honestly-unscored).
-- ------------------------------------------------------------
create or replace function public.clear_metric_target(
  p_metric_key text,
  p_business_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_business uuid;
  v_staff_id uuid;
  v_rows integer := 0;
begin
  if p_metric_key is null or length(btrim(p_metric_key)) = 0 then
    raise exception using errcode = '22023', message = 'METRIC_KEY_REQUIRED';
  end if;

  v_business := p_business_id;
  if v_business is null then
    select cs.business_id into v_business
      from public.get_current_staff() cs
     order by cs.id
     limit 1;
  end if;

  if v_business is null then
    raise exception using errcode = '42501', message = 'NOT_PERMITTED';
  end if;

  select s.id into v_staff_id
    from public.staff s
   where s.user_id = (select auth.uid())
     and s.business_id = v_business
     and s.role in ('owner', 'admin')
   limit 1;

  if v_staff_id is null then
    raise exception using errcode = '42501', message = 'NOT_PERMITTED';
  end if;

  update public.kpi_metrics
     set target_value = null,
         target_date  = null
   where business_id = v_business
     and metric_key = p_metric_key;
  get diagnostics v_rows = row_count;

  -- See set_metric_target: the caller refreshes the score, not this function.
  return jsonb_build_object(
    'ok', true, 'business_id', v_business,
    'metric_key', p_metric_key, 'rows_cleared', v_rows
  );
end;
$$;

-- ------------------------------------------------------------
-- 3. Carry a chosen target into each newly computed period.
--    Without this, the next monthly refresh inserts a target-less row and the
--    health score silently returns to NULL — the original defect, recurring.
-- ------------------------------------------------------------
create or replace function public.propagate_metric_target()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.target_value is null and new.metric_key is not null then
    select km.target_value into new.target_value
      from public.kpi_metrics km
     where km.business_id = new.business_id
       and km.metric_key  = new.metric_key
       and km.target_value is not null
     order by km.period_end desc nulls last, km.created_at desc
     limit 1;
  end if;
  return new;
end;
$$;

drop trigger if exists propagate_metric_target_trg on public.kpi_metrics;
create trigger propagate_metric_target_trg
  before insert on public.kpi_metrics
  for each row execute function public.propagate_metric_target();

-- ------------------------------------------------------------
-- 4. What the user can set, with its current state — drives the UI that turns
--    the "Set targets on your key metrics" prompt into something actionable.
-- ------------------------------------------------------------
create or replace function public.list_metric_targets(p_business_id uuid default null)
returns table (
  metric_key    text,
  label         text,
  category      text,
  unit          text,
  dimension     text,
  direction     text,
  weight        numeric,
  current_value numeric,
  target_value  numeric,
  target_date   date,
  period_end    date,
  is_scored     boolean
)
language sql
security definer
set search_path = ''
stable
as $$
  with target_business as (
    select coalesce(
      p_business_id,
      (select cs.business_id from public.get_current_staff() cs
        order by cs.id limit 1)
    ) as business_id
  )
  select
    d.key,
    coalesce(hm.label, d.name),
    d.category,
    d.unit,
    hm.dimension,
    hm.direction,
    hm.weight,
    km.current_value,
    km.target_value,
    km.target_date,
    km.period_end,
    -- §21: a metric only contributes to the score with BOTH actual and target.
    (km.current_value is not null
      and km.target_value is not null
      and km.target_value <> 0) as is_scored
  from target_business tb
  join public.metric_definitions d on true
  left join public.health_metric_map hm on hm.metric_key = d.key
  left join lateral (
    select k.current_value, k.target_value, k.target_date, k.period_end
      from public.kpi_metrics k
     where k.business_id = tb.business_id
       and k.metric_key  = d.key
     order by k.period_end desc nulls last, k.created_at desc
     limit 1
  ) km on true
  where tb.business_id is not null
    and exists (
      select 1 from public.get_current_staff() cs
       where cs.business_id = tb.business_id
    )
  order by
    (case when hm.dimension is null then 1 else 0 end),
    hm.dimension,
    d.name;
$$;

-- ------------------------------------------------------------
-- 5. Grants — authenticated only. The write RPCs authorise internally against
--    the caller's own staff row, so granting EXECUTE cannot escalate.
-- ------------------------------------------------------------
revoke all on function public.set_metric_target(text, numeric, uuid, date) from public, anon;
revoke all on function public.clear_metric_target(text, uuid) from public, anon;
revoke all on function public.list_metric_targets(uuid) from public, anon;

grant execute on function public.set_metric_target(text, numeric, uuid, date) to authenticated;
grant execute on function public.clear_metric_target(text, uuid) to authenticated;
grant execute on function public.list_metric_targets(uuid) to authenticated;

comment on function public.set_metric_target(text, numeric, uuid, date) is
  'Owner/admin sets the target for a governed metric across every period, so
   compute_business_health can score it. Closes the dead end where the cockpit
   said "set targets" with no surface to do so. Authorises against a staff row
   with role owner/admin IN the target business.';
comment on function public.list_metric_targets(uuid) is
  'Metric target state for the current business: which metrics are scoreable
   and which still need a target. §21 — a metric scores only with actual AND target.';
