-- zzzzzzzzzzzzzzzzzzzzzzzzz_notification_read_confidentiality.sql
--
-- NTF-01, the second half. PR #495 closed the cross-tenant WRITE (a member of
-- business B could queue an email to a staff row of business A). This closes the
-- READ side, which the same ledger row covers: "a notification about a restricted
-- record carries no restricted text for an unauthorized recipient".
--
-- THE DEFECT (reproduced on the full chain)
-- `notifications_member_manage` is a single FOR ALL policy:
--
--   USING (user_id = auth.uid()
--          OR business_id IN (SELECT s.business_id FROM get_current_staff() s))
--
-- The `business_id` disjunct makes every notification in the business readable by
-- every member of it. A notification addressed to one person (a payroll or
-- disciplinary notice, an intelligence alert about a restricted record) is
-- readable by any colleague in the same tenant. The app's own bell query is
-- written to match:
--
--   .or(`staff_id.eq.${staff.id},business_id.eq.${staff.business_id}`)
--
-- so the leak is reachable from the UI, not only from a crafted request.
-- MEASURED on the chain: an owner raised a notification addressed to themselves
-- with `staff_id`/`user_id` set to their own staff row; a plain staff member of
-- the same business then read it (both a bare SELECT and the bell's exact query
-- returned the row).
--
-- THE FIX
-- Split the single FOR ALL policy into per-command policies so the read boundary
-- can be the RECIPIENT while the write boundary stays the BUSINESS:
--
--   SELECT / UPDATE / DELETE -> the caller is the addressed recipient
--                               (user_id = auth.uid(), or staff_id is one of the
--                               caller's own staff rows);
--   INSERT                   -> stays business-scoped, because the meeting-invite
--                               path legitimately addresses a COLLEAGUE. The
--                               recipient tenant guard from PR #495 still runs
--                               first, so the recipient must be a member of the
--                               business the row is written into.
--
-- Fail-closed by construction: a future writer that sets neither `user_id` nor
-- `staff_id` (a hypothetical business-wide row) becomes invisible rather than
-- world-readable. No such writer exists today -- `broadcast_notification` fans
-- out one row per member with `user_id` set, and every other writer sets
-- `staff_id` or `user_id`.
--
-- Frontend: `NotificationBell` is the only consumer that read the business-wide
-- union; it now reads the caller's own rows (`user_id` or `staff_id`), which is
-- the union of both addressing styles actually in use and therefore shows the
-- same notifications it showed before, minus colleagues'.

-- ---------------------------------------------------------------------------
-- 1. Replace the single FOR ALL policy with per-command policies.
-- ---------------------------------------------------------------------------
drop policy if exists notifications_member_manage on public.notifications;

drop policy if exists notifications_recipient_read on public.notifications;
create policy notifications_recipient_read on public.notifications
  for select to authenticated
  using (
    user_id = auth.uid()
    or staff_id in (select s.id from public.get_current_staff() s)
  );

drop policy if exists notifications_recipient_update on public.notifications;
create policy notifications_recipient_update on public.notifications
  for update to authenticated
  using (
    user_id = auth.uid()
    or staff_id in (select s.id from public.get_current_staff() s)
  )
  with check (
    user_id = auth.uid()
    or staff_id in (select s.id from public.get_current_staff() s)
  );

drop policy if exists notifications_recipient_delete on public.notifications;
create policy notifications_recipient_delete on public.notifications
  for delete to authenticated
  using (
    user_id = auth.uid()
    or staff_id in (select s.id from public.get_current_staff() s)
  );

drop policy if exists notifications_business_insert on public.notifications;
create policy notifications_business_insert on public.notifications
  for insert to authenticated
  with check (
    user_id = auth.uid()
    or business_id in (select s.business_id from public.get_current_staff() s)
  );

-- ---------------------------------------------------------------------------
-- 2. Self-assert the boundary exists, so a later re-declaration cannot silently
--    reintroduce a business-wide read policy.
-- ---------------------------------------------------------------------------
do $verify$
declare
  v_wide int;
begin
  -- No SELECT/ALL policy may gate a read on the row's own business_id. The
  -- match is deliberately the precise predicate shape, not the bare word:
  -- `get_current_staff()` returns a column NAMED business_id, so a substring
  -- search for the word alone would match the recipient policies' own
  -- `staff_id IN (SELECT s.id FROM get_current_staff() s(id, business_id, role))`
  -- and report a false positive. The wide policy's distinctive shape is
  -- `business_id IN ( SELECT s.business_id ...` (or `business_id = ...`).
  select count(*) into v_wide
    from pg_policies
   where schemaname = 'public'
     and tablename = 'notifications'
     and cmd in ('SELECT', 'ALL')
     and qual is not null
     and (
       qual like '%business_id IN ( SELECT s.business_id%'
       or qual like '%business_id = %'
       or qual like '%business_id IN (SELECT s.business_id%'
     );

  if v_wide > 0 then
    raise exception
      'notifications still has a business-wide read policy (% found)', v_wide;
  end if;

  if not exists (
    select 1 from pg_policies
     where schemaname = 'public' and tablename = 'notifications'
       and policyname = 'notifications_recipient_read'
  ) then
    raise exception 'notifications_recipient_read was not created';
  end if;

  if exists (
    select 1 from pg_policies
     where schemaname = 'public' and tablename = 'notifications'
       and policyname = 'notifications_member_manage'
  ) then
    raise exception 'the wide notifications_member_manage policy survived';
  end if;
end
$verify$;
