-- Finance readers only. Business-facing funnel and attribution RPCs retain
-- their existing tenant-membership checks; these two functions are global ops.
create or replace function public.has_riverways_permission(p_permission text)
returns boolean
language sql
security definer
set search_path = public, auth, pg_temp
as $$
  select
    coalesce(public.is_riverways_admin(), false)
    and exists (
      select 1
      from public.riverways_platform_role_grants g
      where g.user_id = auth.uid()
        and g.revoked_at is null
        and case p_permission
          when 'platform.governance' then g.role_key = 'platform_owner'
          when 'platform.accounts.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.errors.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.operations.read' then g.role_key in ('platform_owner','platform_admin','auditor')
          when 'platform.accounts.manage' then g.role_key in ('platform_owner','platform_admin')
          when 'security.reports.read' then g.role_key in ('platform_owner','security_admin')
          when 'security.reports.manage' then g.role_key in ('platform_owner','security_admin')
          when 'security.audit.read' then g.role_key in ('platform_owner','security_admin','auditor')
          when 'support.cases.read' then g.role_key in ('platform_owner','platform_admin','support_operator')
          when 'finance.operations' then g.role_key in ('platform_owner','finance_admin')
          when 'platform.audit.read' then g.role_key in ('platform_owner','auditor')
          else false
        end
    );
$$;

create or replace function public.payment_closeout_report(p_days integer default 90)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_days integer := least(greatest(coalesce(p_days, 90), 1), 365);
  v_result jsonb;
begin
  if not public.has_riverways_permission('finance.operations') then
    return jsonb_build_object('authorized', false);
  end if;

  with base as (
    select
      t.id,
      t.business_id,
      b.name as business_name,
      t.status,
      t.amount_cents,
      t.currency,
      t.provider_reference,
      public.payment_is_e2e_test(t.metadata) as is_test,
      lower(coalesce(t.metadata #>> '{paystack_status}', '')) as provider_status,
      lower(coalesce(t.metadata #>> '{gateway_response}', '')) as gateway_response,
      -- Requested-amount / fee evidence recorded by the provider verification
      -- path (paystack-webhook / paystack-verify / paystack-reconcile).
      nullif(t.metadata #>> '{provider_requested_amount}', '') is not null
        or nullif(t.metadata #>> '{provider_amount}', '') is not null as has_provider_evidence,
      nullif(t.metadata #>> '{fees}', '') is not null as has_fees,
      -- The checkout records the requested amount breakdown it computed.
      nullif(t.metadata #>> '{total_amount_cents}', '') is not null as has_requested_breakdown,
      case when t.metadata #>> '{base_amount_cents}' ~ '^-?[0-9]{1,15}
        + case when t.metadata #>> '{tax_amount_cents}' ~ '^-?[0-9]{1,15} as requested_from_breakdown,
      case when t.metadata #>> '{total_amount_cents}' ~ '^-?[0-9]{1,15} as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$; then (t.metadata #>> '{base_amount_cents}')::bigint else 0 end
        + coalesce((t.metadata #>> '{tax_amount_cents}')::bigint, 0) as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$; then (t.metadata #>> '{tax_amount_cents}')::bigint else 0 end as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$; then (t.metadata #>> '{base_amount_cents}')::bigint else 0 end
        + coalesce((t.metadata #>> '{tax_amount_cents}')::bigint, 0) as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$; then (t.metadata #>> '{total_amount_cents}')::bigint else -1 end as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$; then (t.metadata #>> '{base_amount_cents}')::bigint else 0 end
        + coalesce((t.metadata #>> '{tax_amount_cents}')::bigint, 0) as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$; then (t.metadata #>> '{tax_amount_cents}')::bigint else 0 end as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$; then (t.metadata #>> '{base_amount_cents}')::bigint else 0 end
        + coalesce((t.metadata #>> '{tax_amount_cents}')::bigint, 0) as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$;

create or replace function public.pending_payment_requests()
returns jsonb as $$
begin
  if not public.has_riverways_permission('finance.operations') then
    return jsonb_build_object('authorized', false, 'requests', '[]'::jsonb);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'requests', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', r.reference,
        'business_id', r.business_id,
        'business_name', b.name,
        'plan_code', r.plan_code,
        'billing_cycle', r.billing_cycle,
        'amount_cents', r.amount_cents,
        'currency', r.currency,
        'created_at', r.created_at
      ) order by r.created_at)
      from public.payment_requests r
      join public.businesses b on b.id = r.business_id
      where r.status = 'pending'
    ), '[]'::jsonb)
  );
end;
$$ language plpgsql security definer set search_path = public, pg_temp;

grant execute on function public.pending_payment_requests() to authenticated;

-- Rename the legacy 'paystack' feature flag to 'payments' (feature flags are
-- a plan JSONB; businesses keep whatever their plan already unlocks).
create or replace function public.get_plan_features(p_plan text)
returns jsonb as $$
declare
  plan_features jsonb;
begin
  plan_features := case p_plan
    when 'free' then '{"time_tracking": false, "invoicing": false, "api_access": false, "custom_branding": false, "advanced_analytics": false, "unlimited_team": false, "multi_currency": false, "automations": false, "campaigns": false, "social_media": false, "whatsapp": false, "sms": false, "payments": false, "multi_bank": false, "inventory": false, "projects": true, "crm": true, "support_tickets": false, "live_chat": false, "knowledge_base": false, "recognition": false}'::jsonb
    when 'starter' then '{"time_tracking": false, "invoicing": false, "api_access": false, "custom_branding": false, "advanced_analytics": false, "unlimited_team": false, "multi_currency": false, "automations": false, "campaigns": false, "social_media": false, "whatsapp": false, "sms": false, "payments": false, "multi_bank": false, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": false, "recognition": false}'::jsonb
    when 'team' then '{"time_tracking": true, "invoicing": true, "api_access": false, "custom_branding": false, "advanced_analytics": false, "unlimited_team": false, "multi_currency": false, "automations": false, "campaigns": false, "social_media": false, "whatsapp": false, "sms": false, "payments": true, "multi_bank": false, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": true, "recognition": true}'::jsonb
    when 'growth' then '{"time_tracking": true, "invoicing": true, "api_access": false, "custom_branding": false, "advanced_analytics": false, "unlimited_team": false, "multi_currency": true, "automations": false, "campaigns": true, "social_media": true, "whatsapp": false, "sms": false, "payments": true, "multi_bank": true, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": true, "recognition": true}'::jsonb
    when 'business' then '{"time_tracking": true, "invoicing": true, "api_access": false, "custom_branding": false, "advanced_analytics": false, "unlimited_team": false, "multi_currency": true, "automations": false, "campaigns": true, "social_media": true, "whatsapp": false, "sms": false, "payments": true, "multi_bank": true, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": true, "recognition": true}'::jsonb
    when 'professional' then '{"time_tracking": true, "invoicing": true, "api_access": false, "custom_branding": false, "advanced_analytics": false, "unlimited_team": false, "multi_currency": true, "automations": false, "campaigns": true, "social_media": true, "whatsapp": false, "sms": false, "payments": true, "multi_bank": true, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": true, "recognition": true}'::jsonb
    when 'pro' then '{"time_tracking": true, "invoicing": true, "api_access": true, "custom_branding": true, "advanced_analytics": true, "unlimited_team": false, "multi_currency": true, "automations": true, "campaigns": true, "social_media": true, "whatsapp": true, "sms": true, "payments": true, "multi_bank": true, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": true, "recognition": true}'::jsonb
    when 'scale' then '{"time_tracking": true, "invoicing": true, "api_access": true, "custom_branding": true, "advanced_analytics": true, "unlimited_team": true, "multi_currency": true, "automations": true, "campaigns": true, "social_media": true, "whatsapp": true, "sms": true, "payments": true, "multi_bank": true, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": true, "recognition": true}'::jsonb
    when 'enterprise' then '{"time_tracking": true, "invoicing": true, "api_access": true, "custom_branding": true, "advanced_analytics": true, "unlimited_team": true, "multi_currency": true, "automations": true, "campaigns": true, "social_media": true, "whatsapp": true, "sms": true, "payments": true, "multi_bank": true, "inventory": true, "projects": true, "crm": true, "support_tickets": true, "live_chat": true, "knowledge_base": true, "recognition": true}'::jsonb
    else '{"time_tracking": false, "invoicing": false, "api_access": false, "custom_branding": false, "advanced_analytics": false, "unlimited_team": false, "multi_currency": false, "automations": false, "campaigns": false, "social_media": false, "whatsapp": false, "sms": false, "payments": false, "multi_bank": false, "inventory": false, "projects": false, "crm": false, "support_tickets": false, "live_chat": false, "knowledge_base": false, "recognition": false}'::jsonb
  end;
  return plan_features;
end;
$$ language plpgsql;

update public.business_entitlements
set features = (features - 'paystack') || jsonb_build_object('payments', features->'paystack')
where features ? 'paystack';

-- Ops hygiene: the platform no longer integrates these providers. Drop their
-- seeded health-check rows so the ops console reflects reality.
do $$
begin
  if to_regclass('public.platform_integration_status') is not null then
    delete from public.platform_integration_status where integration in ('paystack','flutterwave','termii','resend','whatsapp','meta');
  end if;
  if to_regclass('public.platform_alert_thresholds') is not null then
    delete from public.platform_alert_thresholds
    where key ~ '^(paystack|flutterwave|termii|resend|whatsapp|meta)\.'
       or (system in ('payments','notifications') and key not like 'supabase.%');
  end if;
end $$;
