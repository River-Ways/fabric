-- Queue one welcome email when a new owner workspace is created.
--
-- This is intentionally an enqueue-only trigger. Business creation must never
-- depend on Resend, pg_net, edge-function availability or email delivery.
-- Existing businesses are not backfilled or sent retroactive messages.
--
-- Delivery remains asynchronous through the canonical email_events fanout.

create or replace function public.queue_owner_welcome_email()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_recipient text;
  v_business_name text;
  v_business_created_at timestamptz;
begin
  if new.role <> 'owner' or new.user_id is null or new.business_id is null then
    return new;
  end if;

  -- Resolve the verified account email from Supabase Auth, not client input.
  select lower(trim(u.email))
    into v_recipient
    from auth.users u
   where u.id = new.user_id
     and u.email is not null
     and u.email_confirmed_at is not null
   limit 1;

  select b.name, b.created_at
    into v_business_name, v_business_created_at
    from public.businesses b
   where b.id = new.business_id
   limit 1;

  if nullif(v_recipient, '') is null or nullif(trim(v_business_name), '') is null then
    return new;
  end if;

  -- Only the owner row created alongside a brand-new business qualifies.
  -- A later owner transfer or staff repair must not trigger a first-run email.
  if v_business_created_at is null
     or new.created_at is null
     or v_business_created_at < new.created_at - interval '5 minutes'
     or v_business_created_at > new.created_at + interval '5 minutes' then
    return new;
  end if;

  -- Do not send retroactively or create a duplicate if an owner row is
  -- reinserted by a controlled recovery path.
  if exists (
    select 1
      from public.email_events e
     where e.business_id = new.business_id
       and e.template = 'welcome'
       and e.status <> 'cancelled'
  ) then
    return new;
  end if;

  perform public.queue_email(
    new.business_id,
    'welcome',
    v_recipient,
    jsonb_build_object(
      'product_name', 'Avenize',
      'name', coalesce(nullif(trim(new.name), ''), split_part(v_recipient, '@', 1)),
      'business_name', v_business_name,
      'app_url', 'https://app.avenize.com/app'
    ),
    new.user_id
  );

  return new;
exception when others then
  -- Welcome email is best-effort and must never roll back workspace creation.
  return new;
end;
$$;

revoke all on function public.queue_owner_welcome_email() from public, anon, authenticated;

drop trigger if exists staff_owner_welcome_email on public.staff;
create trigger staff_owner_welcome_email
  after insert on public.staff
  for each row
  when (new.role = 'owner')
  execute function public.queue_owner_welcome_email();

comment on function public.queue_owner_welcome_email() is
  'Best-effort enqueue of one welcome email for a newly created owner workspace. Does not send retroactive mail and never blocks business creation.';
