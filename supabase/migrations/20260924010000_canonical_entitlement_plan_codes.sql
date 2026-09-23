-- Canonical entitlement plan closure.
-- Public product vocabulary: free, starter, team, business, pro, scale.
-- Legacy values are normalized once and rejected thereafter.

begin;

update public.business_entitlements
set plan = case
  when plan in ('professional', 'growth') then 'team'
  when plan = 'enterprise' then 'scale'
  else plan
end
where plan in ('professional', 'growth', 'enterprise');

alter table public.business_entitlements
  drop constraint if exists business_entitlements_plan_check;

alter table public.business_entitlements
  add constraint business_entitlements_plan_check
  check (plan in ('free','starter','team','business','pro','scale'));

create or replace function public.resolve_plan_tier(p_business_id uuid)
returns integer
language plpgsql
stable
set search_path = public, extensions, auth, storage, pg_temp
as $$
declare
  v_plan text;
begin
  select e.plan into v_plan
  from public.business_entitlements e
  where e.business_id = p_business_id;

  return case coalesce(v_plan, 'free')
    when 'free' then 0
    when 'starter' then 1
    when 'team' then 2
    when 'business' then 3
    when 'pro' then 4
    when 'scale' then 5
    else 0
  end;
end;
$$;

create or replace function public.get_plan_features(p_plan text)
returns jsonb
language plpgsql
set search_path = public, extensions, auth, storage, pg_temp
as $$
begin
  return case p_plan
    when 'free' then jsonb_build_object(
      'time_tracking',false,'invoicing',false,'api_access',false,
      'custom_branding',false,'advanced_analytics',false,'unlimited_team',false,
      'multi_currency',false,'automations',false,'campaigns',false,
      'social_media',false,'whatsapp',false,'sms',false,'paystack',false,
      'multi_bank',false,'inventory',false,'projects',true,'crm',true,
      'support_tickets',false,'live_chat',false,'knowledge_base',false,
      'recognition',false)
    when 'starter' then jsonb_build_object(
      'time_tracking',false,'invoicing',false,'api_access',false,
      'custom_branding',false,'advanced_analytics',false,'unlimited_team',false,
      'multi_currency',false,'automations',false,'campaigns',false,
      'social_media',false,'whatsapp',false,'sms',false,'paystack',false,
      'multi_bank',false,'inventory',true,'projects',true,'crm',true,
      'support_tickets',true,'live_chat',true,'knowledge_base',false,
      'recognition',false)
    when 'team' then jsonb_build_object(
      'time_tracking',true,'invoicing',true,'api_access',false,
      'custom_branding',false,'advanced_analytics',false,'unlimited_team',false,
      'multi_currency',false,'automations',false,'campaigns',false,
      'social_media',false,'whatsapp',false,'sms',false,'paystack',true,
      'multi_bank',false,'inventory',true,'projects',true,'crm',true,
      'support_tickets',true,'live_chat',true,'knowledge_base',true,
      'recognition',true)
    when 'business' then jsonb_build_object(
      'time_tracking',true,'invoicing',true,'api_access',false,
      'custom_branding',false,'advanced_analytics',false,'unlimited_team',false,
      'multi_currency',true,'automations',false,'campaigns',true,
      'social_media',true,'whatsapp',false,'sms',false,'paystack',true,
      'multi_bank',true,'inventory',true,'projects',true,'crm',true,
      'support_tickets',true,'live_chat',true,'knowledge_base',true,
      'recognition',true)
    when 'pro' then jsonb_build_object(
      'time_tracking',true,'invoicing',true,'api_access',true,
      'custom_branding',true,'advanced_analytics',true,'unlimited_team',false,
      'multi_currency',true,'automations',true,'campaigns',true,
      'social_media',true,'whatsapp',true,'sms',true,'paystack',true,
      'multi_bank',true,'inventory',true,'projects',true,'crm',true,
      'support_tickets',true,'live_chat',true,'knowledge_base',true,
      'recognition',true)
    when 'scale' then jsonb_build_object(
      'time_tracking',true,'invoicing',true,'api_access',true,
      'custom_branding',true,'advanced_analytics',true,'unlimited_team',true,
      'multi_currency',true,'automations',true,'campaigns',true,
      'social_media',true,'whatsapp',true,'sms',true,'paystack',true,
      'multi_bank',true,'inventory',true,'projects',true,'crm',true,
      'support_tickets',true,'live_chat',true,'knowledge_base',true,
      'recognition',true)
    else jsonb_build_object(
      'time_tracking',false,'invoicing',false,'api_access',false,
      'custom_branding',false,'advanced_analytics',false,'unlimited_team',false,
      'multi_currency',false,'automations',false,'campaigns',false,
      'social_media',false,'whatsapp',false,'sms',false,'paystack',false,
      'multi_bank',false,'inventory',false,'projects',false,'crm',false,
      'support_tickets',false,'live_chat',false,'knowledge_base',false,
      'recognition',false)
  end;
end;
$$;

commit;
