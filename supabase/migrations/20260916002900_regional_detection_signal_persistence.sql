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
set search_path = public, extensions, pg_temp
as $function$
declare
  v_user uuid := auth.uid();
  v_country text := upper(nullif(trim(p_country_code),''));
  v_locale text := nullif(trim(p_locale),'');
  v_language text := nullif(trim(p_language),'');
  v_timezone text := nullif(trim(p_timezone),'');
  v_source text := lower(coalesce(p_country_source,'user_selected'));
  v_business uuid;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_country_confirmed and v_country is null then raise exception 'Confirmed country is required'; end if;
  if p_country_confirmed and not exists (select 1 from public.avenize_country_localizations where country_code=v_country and is_active=true) then
    raise exception 'Country is not currently supported by Avenize: %',v_country;
  end if;
  if v_source not in ('user_selected','ip','browser','system') then raise exception 'Invalid country source'; end if;

  select s.business_id into v_business
  from public.staff s
  where s.user_id=v_user and coalesce(s.is_active,s.active,true)
  order by s.created_at
  limit 1;

  insert into public.user_locale(user_id,language,locale,timezone,country_code,detected_country_code,country_confirmed,country_source,locale_source,updated_at)
  values(v_user,v_language,v_locale,v_timezone,case when p_country_confirmed then v_country else null end,case when not p_country_confirmed then v_country else null end,p_country_confirmed,v_source,'user',now())
  on conflict (user_id) do update set
    language=coalesce(excluded.language,user_locale.language),
    locale=coalesce(excluded.locale,user_locale.locale),
    timezone=coalesce(excluded.timezone,user_locale.timezone),
    country_code=case when p_country_confirmed then v_country else user_locale.country_code end,
    detected_country_code=case when not p_country_confirmed then v_country else user_locale.detected_country_code end,
    country_confirmed=case when p_country_confirmed then true else user_locale.country_confirmed end,
    country_source=case when p_country_confirmed then v_source else user_locale.country_source end,
    locale_source='user',updated_at=now();

  insert into public.user_preferences(user_id,language,timezone,updated_at)
  values(v_user,v_language,v_timezone,now())
  on conflict (user_id) do update set
    language=coalesce(excluded.language,user_preferences.language),
    timezone=coalesce(excluded.timezone,user_preferences.timezone),
    updated_at=now();

  return public.get_business_regional_context(v_business);
end;
$function$;

revoke execute on function public.set_user_localization(text,text,text,text,boolean,text) from anon;
grant execute on function public.set_user_localization(text,text,text,text,boolean,text) to authenticated;
