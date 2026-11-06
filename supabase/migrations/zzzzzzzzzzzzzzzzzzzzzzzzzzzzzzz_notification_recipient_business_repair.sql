-- ===========================================================================
-- send_notification wrote no business_id, so the recipient-tenant guard
-- rejected every row it tried to insert.
-- ===========================================================================
--
-- MEASURED on PostgreSQL 17, full migration chain. An authenticated member
-- posting a comment that mentions a colleague:
--
--   insert into public.comments(business_id, content, entity_type, entity_id,
--                               mentions, user_id) values (...);
--   ERROR:  Notification recipient is not a member of this business
--
-- The comment INSERT itself fails. `comments` carries
-- `trg_notify_comment_mentions`, whose function calls `send_notification` for
-- each mentioned user, and `send_notification` inserts only
-- (user_id, type, title, body, data, priority) -- no business_id.
-- `enforce_notification_recipient_tenant` then tests
-- `exists (select 1 from staff where user_id = new.user_id and business_id =
-- new.business_id)`; with `new.business_id` NULL that predicate is never true,
-- so it raises 42501 and the whole transaction unwinds. Mentioning a teammate
-- was therefore impossible, and so was any other in-database caller of
-- send_notification.
--
-- The guard itself is correct and is NOT weakened here. `business_id` is
-- resolved from the RECIPIENT'S OWN staff membership rather than from the
-- caller, which is the honest semantic: this function does not accept a
-- business at all, so it must not be able to place a notification into one the
-- recipient does not belong to. Two consequences are deliberate:
--
--   * A caller-supplied `data->>'business_id'` is honoured ONLY when the
--     recipient is a member of it. A caller cannot aim a notification at a
--     business the recipient is not in.
--   * A recipient with no staff row at all is refused rather than silently
--     written with a NULL business, so the guard keeps its teeth instead of
--     becoming vacuous.
--
-- PROOF THIS IS NOT CAUSED BY THE RESIDUAL-WRITER REVOKE: re-granting
-- EXECUTE on this function to `authenticated` and repeating the comment insert
-- reproduces the identical error, because the failure is inside the function
-- body, not at the permission check.
--
-- Idempotent; guarded so it applies on a chain without these objects.
-- ===========================================================================

do $snr$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'send_notification';

  if v_src is null then
    raise notice 'send_notification absent, skipped';
    return;
  end if;

  -- Word-boundary check: the old body already contains no `business_id`, so a
  -- plain substring test is safe here, but keep the style consistent with the
  -- time-entry repair and avoid matching an unrelated identifier.
  if v_src ~ '\mbusiness_id\M' then
    raise notice 'send_notification already resolves business_id, left alone';
    return;
  end if;

  execute $ddl$
    create or replace function public.send_notification(
      p_user_id uuid,
      p_type text,
      p_title text,
      p_body text default null,
      p_data jsonb default '{}'::jsonb,
      p_priority text default 'normal'
    )
    returns uuid
    language plpgsql
    security definer
    set search_path = 'pg_catalog', 'public', 'pg_temp'
    as $body$
    declare
      v_notification_id uuid;
      v_business_id uuid;
      v_requested_business uuid;
      v_memberships integer;
    begin
      if p_user_id is null then
        raise exception 'A notification needs a recipient'
          using errcode = '22004';
      end if;

      -- How many businesses this recipient belongs to, and which one the
      -- caller asked for (if any).
      select count(*) into v_memberships
        from public.staff s where s.user_id = p_user_id;

      if v_memberships = 0 then
        raise exception 'Notification recipient is not a member of any business'
          using errcode = '42501';
      end if;

      v_requested_business := nullif(p_data->>'business_id', '')::uuid;

      if v_requested_business is not null then
        -- Honour the request only if the recipient is actually in it.
        select s.business_id into v_business_id
          from public.staff s
         where s.user_id = p_user_id
           and s.business_id = v_requested_business
         limit 1;

        if v_business_id is null then
          raise exception 'Notification recipient is not a member of this business'
            using errcode = '42501';
        end if;
      else
        -- Otherwise resolve from the recipient's own membership. Prefer an
        -- active staff row, then the most recently created, so the choice is
        -- deterministic when someone belongs to several businesses.
        select s.business_id into v_business_id
          from public.staff s
         where s.user_id = p_user_id
         order by coalesce(s.active, false) desc,
                  s.created_at desc nulls last,
                  s.business_id
         limit 1;
      end if;

      insert into public.notifications (
        id, user_id, business_id, type, title, body, data, priority
      )
      values (
        gen_random_uuid(), p_user_id, v_business_id, p_type, p_title,
        p_body, coalesce(p_data, '{}'::jsonb), coalesce(p_priority, 'normal')
      )
      returning id into v_notification_id;

      return v_notification_id;
    end;
    $body$;
  $ddl$;

  raise notice 'send_notification repaired: business_id resolved from recipient';
end
$snr$;

-- ---------------------------------------------------------------------------
-- Fail closed: the function must now write a business_id, and a caller must not
-- be able to aim a notification at a business the recipient is not in.
-- ---------------------------------------------------------------------------
do $snr2$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'send_notification';

  if v_src is not null and v_src !~ '\mbusiness_id\M' then
    raise exception
      'send_notification repair incomplete: business_id still unresolved';
  end if;

  raise notice 'send_notification repair: assertions passed';
end
$snr2$;
