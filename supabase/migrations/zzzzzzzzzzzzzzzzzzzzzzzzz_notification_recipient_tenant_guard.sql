-- zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql
--
-- NTF-01 (docs/COMMUNICATION_COLLABORATION_GAP_LEDGER.md, P0/P1): notification
-- content confidentiality. The ledger asked whether the email fan-out could
-- place restricted text in front of the wrong person. It can, and the reason is
-- a cross-tenant WRITE, not the fan-out's own logic.
--
-- THE DEFECT (reproduced on the chain)
-- `notifications.staff_id` has NO foreign key, and the RLS policy
-- `notifications_member_manage` gates the row on `business_id` only. So a member
-- of business B could insert:
--
--   business_id = B, staff_id = <a staff row belonging to business A>,
--   channel = 'email', title = 'Payroll deduction notice', body = '...'
--
-- The insert passes RLS (the business_id is B, and they are a member of B), and
-- then `notify_email_channel` resolves the recipient from `NEW.staff_id` -- the
-- business-A address -- and queues the email. MEASURED: the row was created and
-- `email_events` held `recipient = owner-a@ntf.test`, `business_id = B`. One
-- tenant can therefore send arbitrary text, over Avenize's verified sending
-- domain, to another tenant's employee. That is the NTF-01 concern realised, and
-- it is a write-side authorization hole, so fixing the fan-out alone would leave
-- the door open for any future consumer of `notifications`.
--
-- THE FIX, TWO LAYERS
-- 1. A BEFORE INSERT guard: when the insert carries a real session
--    (`auth.uid()` is not null), the recipient must belong to the notification's
--    business. Verified against every legitimate writer before enabling it:
--      * client inserts (NotificationsCenter, Meetings) pass `staff_id` taken
--        from the same business;
--      * the two RPC writers (meeting report, meeting lifecycle) pass `user_id`
--        taken from a participant staff row of the same business;
--      * service-role/cron inserts carry no JWT and are deliberately not gated --
--        they are trusted server-side writers, and blocking them would break the
--        digest and lifecycle rails.
--    Nothing legitimate is refused; the spoof is.
-- 2. The email fan-out independently refuses to queue when the resolved
--    recipient is not a member of `NEW.business_id`. Defence in depth: layer 1
--    covers authenticated writers, layer 2 also covers a service-role insert
--    that carries a mismatched id. An email is the irreversible half of this
--    (it leaves the platform), so it gets its own check rather than trusting
--    that every writer passed through layer 1.

-- ---------------------------------------------------------------------------
-- 1. Recipient must belong to the notification's business.
-- ---------------------------------------------------------------------------
create or replace function public.enforce_notification_recipient_tenant()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  -- Trusted server-side writers (cron, edge functions, service role) carry no
  -- session. They are not the threat model for this guard.
  if v_uid is null then
    return new;
  end if;

  if new.staff_id is not null then
    if not exists (
      select 1 from public.staff s
       where s.id = new.staff_id
         and s.business_id = new.business_id
    ) then
      raise exception 'Notification recipient is not a member of this business'
        using errcode = '42501';
    end if;
  end if;

  if new.user_id is not null then
    if not exists (
      select 1 from public.staff s
       where s.user_id = new.user_id
         and s.business_id = new.business_id
    ) then
      raise exception 'Notification recipient is not a member of this business'
        using errcode = '42501';
    end if;
  end if;

  return new;
end
$fn$;

drop trigger if exists enforce_notification_recipient_tenant_trg on public.notifications;
create trigger enforce_notification_recipient_tenant_trg
  before insert on public.notifications
  for each row execute function public.enforce_notification_recipient_tenant();

-- ---------------------------------------------------------------------------
-- 2. The email fan-out refuses a recipient outside the notification's business.
--    `notify_email_channel` is re-declared from
--    zzzzzzzzzzzzzzzzzzzzzzz_notification_email_canonical_route.sql with one
--    added membership check before the queue call; everything else is unchanged.
-- ---------------------------------------------------------------------------
create or replace function public.notify_email_channel()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_recipient text;
  v_action    text;
  v_pref_ok   boolean := true;
begin
  if new.channel not in ('email', 'both') or new.email_sent is true then
    return new;
  end if;

  if exists (
    select 1 from public.email_events e
     where e.payload->>'notification_id' = new.id::text
  ) then
    return new;
  end if;

  if new.staff_id is not null then
    select nullif(btrim(s.email), '') into v_recipient
      from public.staff s
     where s.id = new.staff_id;
  end if;
  if v_recipient is null and new.user_id is not null then
    select nullif(btrim(u.email), '') into v_recipient
      from auth.users u
     where u.id = new.user_id;
  end if;

  if v_recipient is null then
    return new;
  end if;

  -- Layer 2 of the NTF-01 fix: an email leaves the platform, so verify the
  -- address belongs to the notification's business even if the row got here
  -- through a trusted writer. A recipient outside the tenant is never queued.
  if not exists (
    select 1 from public.staff s
     where s.business_id = new.business_id
       and lower(nullif(btrim(s.email), '')) = lower(v_recipient)
  ) then
    return new;
  end if;

  if new.user_id is not null then
    select case
             when p.email_enabled is false then false
             when new.category = 'onboarding' then coalesce(p.email_onboarding, true)
             when new.category = 'task'       then coalesce(p.email_tasks, true)
             when new.category = 'payment'    then coalesce(p.email_payments, true)
             when new.category = 'reminder'   then coalesce(p.email_reminders, true)
             when new.category = 'marketing'  then coalesce(p.email_marketing, true)
             else true
           end
      into v_pref_ok
      from public.notification_preferences p
     where p.user_id = new.user_id;
    if not found then
      v_pref_ok := true;
    end if;
  end if;
  if v_pref_ok is not true then
    return new;
  end if;

  v_action := coalesce(new.action_url, new.link);
  if v_action is not null and v_action <> '' and v_action not like 'http%' then
    v_action := 'https://app.avenize.com' || v_action;
  end if;

  perform public.queue_email(
    new.business_id,
    'notification_alert',
    v_recipient,
    jsonb_build_object(
      'notification_id', new.id,
      'title', new.title,
      'message', coalesce(new.body, new.message, ''),
      'category', new.category,
      'action_url', coalesce(v_action, ''),
      'action_text', coalesce(new.action_text, 'Open in Avenize')
    ),
    new.user_id
  );

  update public.notifications
     set email_sent = true,
         email_sent_at = now()
   where id = new.id;

  return new;
exception when others then
  return new;
end;
$fn$;

-- The trigger itself is unchanged from the canonical route migration; re-assert
-- it so this file is self-contained on a fresh chain.
drop trigger if exists notifications_email_fanout on public.notifications;
create trigger notifications_email_fanout
  after insert on public.notifications
  for each row execute function public.notify_email_channel();
