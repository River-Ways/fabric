-- Harden universal lifecycle writes so callers cannot bypass the state machine.
revoke insert, update, delete on public.business_activity_lifecycles from authenticated;
revoke insert, update, delete on public.business_activity_intervals from authenticated;
grant select on public.business_activity_lifecycles to authenticated;
grant select on public.business_activity_intervals to authenticated;

create unique index if not exists uq_business_activity_open_actor_type
  on public.business_activity_lifecycles(business_id, actor_staff_id, lifecycle_type)
  where state in ('open','active','paused');

-- Central regional read contract: the UI, pricing, policy surfaces and Sarah can consume
-- one server-resolved context instead of independently reading country tables.
create or replace function public.get_business_regional_context(p_business_id uuid)
returns jsonb
language plpgsql
security definer
set search_path=public,extensions,pg_temp
as $$
declare
  v_context jsonb;
  v_user uuid := auth.uid();
  v_language text;
  v_user_timezone text;
  v_features jsonb;
  v_policies jsonb;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if not exists (
    select 1 from public.staff s
    where s.business_id=p_business_id
      and s.user_id=v_user
      and coalesce(s.is_active,s.active,true)
  ) then raise exception 'Business access denied'; end if;

  v_context := public.resolve_business_context(p_business_id);

  select coalesce(nullif(up.language,''), nullif(ul.language,''), v_context->>'locale'),
         coalesce(nullif(up.timezone,''), nullif(ul.timezone,''), v_context->>'timezone')
    into v_language, v_user_timezone
  from (select 1) x
  left join public.user_preferences up on up.user_id=v_user
  left join public.user_locale ul on ul.user_id=v_user;

  select coalesce(jsonb_agg(jsonb_build_object(
    'feature_key',feature_key,
    'availability',availability,
    'reason',reason,
    'metadata',metadata
  ) order by feature_key),'[]'::jsonb)
    into v_features
  from public.platform_country_features
  where country_code=(v_context->>'country_code') and active=true;

  select coalesce(jsonb_agg(jsonb_build_object(
    'policy_key',policy_key,
    'policy_version',policy_version,
    'status',status,
    'required',required,
    'content_reference',content_reference,
    'effective_at',effective_at
  ) order by policy_key),'[]'::jsonb)
    into v_policies
  from public.platform_country_policies
  where country_code=(v_context->>'country_code')
    and status='active'
    and (retired_at is null or retired_at > now());

  return v_context || jsonb_build_object(
    'user_language',coalesce(v_language,'en'),
    'user_timezone',coalesce(v_user_timezone,v_context->>'timezone','UTC'),
    'features',v_features,
    'policies',v_policies
  );
end;
$$;

revoke all on function public.get_business_regional_context(uuid) from public;
grant execute on function public.get_business_regional_context(uuid) to authenticated;

-- User localization is user-scoped and never changes the business jurisdiction.
create or replace function public.set_user_localization(
  p_language text default null,
  p_timezone text default null,
  p_locale text default null,
  p_country_code text default null,
  p_country_confirmed boolean default false,
  p_country_source text default 'user_selected'
)
returns jsonb
language plpgsql
security definer
set search_path=public,extensions,pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_country text := upper(nullif(trim(p_country_code),''));
  v_locale text := nullif(trim(p_locale),'');
  v_language text := nullif(trim(p_language),'');
  v_timezone text := nullif(trim(p_timezone),'');
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_country_confirmed and v_country is null then raise exception 'Confirmed country is required'; end if;
  if p_country_confirmed and not exists (select 1 from public.avenize_country_localizations where country_code=v_country and is_active=true) then
    raise exception 'Country is not currently supported by Avenize: %',v_country;
  end if;
  if lower(coalesce(p_country_source,'user_selected')) not in ('user_selected','ip','browser','system') then
    raise exception 'Invalid country source';
  end if;

  insert into public.user_locale(user_id,language,locale,timezone,country_code,country_confirmed,country_source,locale_source,updated_at)
  values(v_user,v_language,v_locale,v_timezone,case when p_country_confirmed then v_country else null end,p_country_confirmed,lower(coalesce(p_country_source,'user_selected')),'user',now())
  on conflict (user_id) do update set
    language=coalesce(excluded.language,user_locale.language),
    locale=coalesce(excluded.locale,user_locale.locale),
    timezone=coalesce(excluded.timezone,user_locale.timezone),
    country_code=case when p_country_confirmed then v_country else user_locale.country_code end,
    country_confirmed=case when p_country_confirmed then true else user_locale.country_confirmed end,
    country_source=case when p_country_confirmed then lower(coalesce(p_country_source,'user_selected')) else user_locale.country_source end,
    locale_source='user',updated_at=now();

  insert into public.user_preferences(user_id,language,timezone,updated_at)
  values(v_user,v_language,v_timezone,now())
  on conflict (user_id) do update set
    language=coalesce(excluded.language,user_preferences.language),
    timezone=coalesce(excluded.timezone,user_preferences.timezone),
    updated_at=now();

  return public.get_business_regional_context((select s.business_id from public.staff s where s.user_id=v_user and coalesce(s.is_active,s.active,true) order by s.created_at limit 1));
end;
$$;

revoke all on function public.set_user_localization(text,text,text,text,boolean,text) from public;
grant execute on function public.set_user_localization(text,text,text,text,boolean,text) to authenticated;

comment on function public.get_business_regional_context(uuid) is 'Canonical regional context for UI, pricing, policies, feature availability and AI; combines business jurisdiction with user language/timezone.';
comment on function public.set_user_localization(text,text,text,text,boolean,text) is 'Updates user language/timezone and optional confirmed country without changing business jurisdiction.';
