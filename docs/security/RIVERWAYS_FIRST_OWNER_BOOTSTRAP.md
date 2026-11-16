# First River Ways platform-owner bootstrap

This is a one-time, operator-controlled database procedure. It is **not** part of an application request, Edge Function, migration, or automatic deployment step. Do not execute it until the identity and approval checks below have been independently completed.

## Preconditions — two-person control

1. Obtain a change/ticket reference and written approval from the accountable River Ways owner.
2. Have a second reviewer independently verify the intended person's immutable Supabase Auth user UUID against the trusted identity record. Do not identify the person by email alone.
3. Verify in the Supabase Auth control plane that the user is active and that the UUID belongs to the intended person.
4. Verify that the same Auth user is already present in `public.riverways_admins`. The SQL below rechecks this and locks both rows.
5. Confirm the target has no active platform-owner grant and that no first-owner bootstrap has already been completed.
6. Run only against the intended project after independently checking its project reference. Never paste a production service-role key into a client, application, chat, or repository.

The operator executing the SQL must record their own identity and the approval reference in the reason. The initial audit row deliberately uses a null `actor_user_id` and `actor_role = 'bootstrap_operator'`: a manual SQL session is not a verified Supabase Auth user session, so it must not fabricate an Auth actor UUID.

## One-time SQL

Replace all three conspicuous placeholders before execution. The UUID must be copied from the independently verified Auth user record. The reason must identify the human operator and approval/ticket reference; keep it factual and between 8 and 1000 characters.

Run the complete block as one transaction in the approved database SQL console. The fixed advisory lock serializes this bootstrap procedure. The block aborts if an active owner already exists, if the UUID is invalid, if the user is not allowlisted, or if the grant/audit pair cannot be verified.

```sql
begin;

select pg_advisory_xact_lock(741928, 1);

do $bootstrap$
declare
  v_target_id uuid;
  v_email text;
  v_grant_id uuid;
  v_reason text := 'REPLACE_WITH_OPERATOR_ID_AND_APPROVAL_REFERENCE';
  v_user_id_text text := 'REPLACE_WITH_VERIFIED_AUTH_USER_UUID';
begin
  if v_user_id_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'Replace the verified Auth user UUID placeholder';
  end if;

  if length(trim(v_reason)) < 8 or length(v_reason) > 1000
     or v_reason like 'REPLACE_WITH_%' then
    raise exception 'Replace the operator and approval reference';
  end if;

  if exists (
    select 1
    from public.riverways_platform_role_grants
    where role_key = 'platform_owner' and revoked_at is null
  ) then
    raise exception 'An active platform owner already exists; bootstrap is not permitted';
  end if;

  select u.id, lower(u.email)
    into v_target_id, v_email
  from auth.users u
  join public.riverways_admins a on lower(a.email) = lower(u.email)
  where u.id = v_user_id_text::uuid
  for share of u, a;

  if not found then
    raise exception 'Verified Auth user is missing or not on the River Ways allowlist';
  end if;

  insert into public.riverways_platform_role_grants
    (user_id, role_key, granted_by, reason)
  values
    (v_target_id, 'platform_owner', null, trim(v_reason))
  returning id into v_grant_id;

  insert into public.riverways_platform_role_audit
    (grant_id, target_user_id, role_key, action, actor_user_id, actor_role, reason)
  values
    (v_grant_id, v_target_id, 'platform_owner', 'granted', null,
     'bootstrap_operator', trim(v_reason));

  if not exists (
    select 1 from public.riverways_platform_role_grants
    where id = v_grant_id and user_id = v_target_id
      and role_key = 'platform_owner' and revoked_at is null
  ) or not exists (
    select 1 from public.riverways_platform_role_audit
    where grant_id = v_grant_id and target_user_id = v_target_id
      and action = 'granted' and actor_user_id is null
      and actor_role = 'bootstrap_operator'
  ) then
    raise exception 'Initial owner grant/audit verification failed';
  end if;
end;
$bootstrap$;

commit;
```

After commit, independently query the grant and audit tables by the verified UUID and approval reference. Confirm exactly one active `platform_owner` grant and its matching `granted` audit row. Then verify the user's `has_riverways_permission('platform.governance')` result through an authenticated session for that user. Do not use a service-role session for this permission check because it does not represent the user's `auth.uid()`.

## Recovery and boundaries

- If any statement fails, the transaction must be rolled back; investigate before retrying.
- Never disable the last-owner guard, create a second bootstrap path, or auto-promote an allowlisted user.
- Subsequent role changes must use the authenticated `riverways-platform-role` Edge Function. It verifies the bearer token, checks the caller's governance permission with that caller's JWT, and derives the actor UUID from the verified Auth user.
- This runbook does not authorize production execution. Production use requires its own explicit change approval and independent review of the exact target project, UUID, SQL, and resulting audit row.
