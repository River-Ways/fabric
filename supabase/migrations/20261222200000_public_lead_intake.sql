-- Public lead intake.
--
-- The public capture form at /leads writes as anon, and anon holds no INSERT
-- on public.leads (verified: 42501 permission denied). So the form could never
-- succeed for a visitor — it fails honestly, but it never works. Granting anon
-- INSERT on the table would re-open the hole 20261222190000 closed: any caller
-- could write into any business with any status or timestamp.
--
-- The narrow shape is a definer-owned intake function. The public caller may
-- supply contact details only; every lifecycle column is set here, so a
-- submission cannot backdate a lead, mark it converted, or distort the
-- response-time and conversion numbers built on those columns.

create or replace function public.submit_public_lead(
  p_business_id   uuid,
  p_full_name     text,
  p_email         text,
  p_phone         text default null,
  p_company_name  text default null,
  p_message       text default null,
  p_interested_in text default null,
  p_source        text default null
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_id uuid;
  v_existing uuid;
begin
  if p_business_id is null then
    raise exception 'a business is required' using errcode = '22023';
  end if;
  if not exists (select 1 from public.businesses b where b.id = p_business_id) then
    raise exception 'unknown business' using errcode = '22023';
  end if;
  if coalesce(btrim(p_full_name), '') = '' or coalesce(btrim(p_email), '') = '' then
    raise exception 'name and email are required' using errcode = '22023';
  end if;
  if length(btrim(p_full_name)) > 200 or length(btrim(p_email)) > 320
     or length(coalesce(p_message, '')) > 4000 then
    raise exception 'submission too long' using errcode = '22023';
  end if;
  if btrim(p_email) !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'invalid email' using errcode = '22023';
  end if;

  -- Repeat submits (a visitor double-clicking, or retrying after a timeout)
  -- return the same lead instead of stacking duplicates in the pipeline.
  select l.id into v_existing
  from public.leads l
  where l.business_id = p_business_id
    and lower(l.email) = lower(btrim(p_email))
    and l.created_at > now() - interval '2 minutes'
  order by l.created_at desc
  limit 1;

  if v_existing is not null then
    return v_existing;
  end if;

  insert into public.leads (
    business_id, full_name, email, phone, company_name, message, interested_in,
    source, referrer, status, assigned_to, contacted_at, converted_at, created_at
  ) values (
    p_business_id, btrim(p_full_name), btrim(p_email), nullif(btrim(p_phone), ''),
    nullif(btrim(p_company_name), ''), nullif(btrim(p_message), ''),
    nullif(btrim(p_interested_in), ''), coalesce(nullif(btrim(p_source), ''), 'website'),
    null, 'new', null, null, null, now()
  )
  returning id into v_id;

  return v_id;
end
$fn$;

revoke all on function public.submit_public_lead(uuid, text, text, text, text, text, text, text) from public;
grant execute on function public.submit_public_lead(uuid, text, text, text, text, text, text, text) to anon, authenticated;

notify pgrst, 'reload schema';
