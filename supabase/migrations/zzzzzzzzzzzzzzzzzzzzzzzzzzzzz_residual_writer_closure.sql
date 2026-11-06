-- ===========================================================================
-- Residual writer closure: the five remaining unguarded SECURITY DEFINER
-- writers found by scripts/audit_rpc_identity_guards.py on the full chain.
-- ===========================================================================
--
-- Method: every SECURITY DEFINER function that takes an identifier (a user id,
-- a business id, or a row id that resolves to a business) and writes, but never
-- consults auth.uid(). SECURITY DEFINER bypasses RLS, so the policy on the
-- underlying table provides no protection -- the function body is the only
-- boundary. Each entry below was read at source (pg_proc.prosrc) before a fix
-- was chosen; none is included on the strength of its name alone.
--
-- Two remedies are used, and the choice is deliberate per function:
--
--   GUARD   -- when a browser caller legitimately exists, the function stays
--              executable and gains a membership/identity check. Removing
--              EXECUTE would break a real user path.
--   REVOKE  -- when NO browser caller exists and every internal caller is
--              itself SECURITY DEFINER (so it reaches the function as the
--              owner and is unaffected by a revoke), the grant is withdrawn
--              from anon and authenticated. This is the stronger, fail-closed
--              option: an unreachable capability should not be reachable.
--              service_role keeps EXECUTE for cron and edge use.
--
-- Idempotent. Every block is guarded so it applies on a chain that lacks the
-- object.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- GUARD: advance_migration(p_job_id, p_stage)
--
-- SECURITY DEFINER, called from src/pages/MigrationPipeline.tsx via
-- supabase.rpc. It resolves the job by primary key and updates its stage with
-- NO check that the job belongs to the caller. `migration_jobs` carries a
-- business-scoped RLS policy, but SECURITY DEFINER bypasses RLS, so the policy
-- is not in the path at all: an authenticated user of business A could advance
-- a migration job belonging to business B.
--
-- Kept executable because the browser calls it; the guard is the canonical
-- business-membership test used throughout this repository.
-- ---------------------------------------------------------------------------
do $advmig$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'advance_migration';
  if v_src is not null and v_src not ilike '%get_current_staff%' then
    execute $ddl$
      create or replace function public.advance_migration(
        p_job_id uuid,
        p_stage text
      )
      returns void
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      begin
        if auth.uid() is null then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        -- The job must belong to a business the caller is a member of.
        if not exists (
          select 1
            from public.migration_jobs j
           where j.id = p_job_id
             and j.business_id in (
               select cs.business_id from public.get_current_staff() cs
             )
        ) then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        update public.migration_jobs
           set stage = p_stage,
               updated_at = now()
         where id = p_job_id;
      end;
      $body$;
    $ddl$;
    raise notice 'advance_migration: business-membership guard added';
  else
    raise notice 'advance_migration: already guarded or absent, left alone';
  end if;
end
$advmig$;

-- ---------------------------------------------------------------------------
-- REVOKE: send_notification(p_user_id, p_type, p_title, p_body, p_data, p_priority)
--
-- SECURITY DEFINER INSERT into `notifications` for an ARBITRARY p_user_id. No
-- membership test, no self-check. Any authenticated user could inject a
-- notification -- including a convincing phishing body -- into any other user's
-- bell, in any business. Measured: a caller with no relationship to the target
-- produced a notifications row addressed to that target.
--
-- No browser caller exists (grep of src/ and supabase/functions/ finds only the
-- automation action_type string 'send_notification', which is dispatched
-- server-side). Every internal caller -- broadcast_notification,
-- notify_comment_mentions, execute_automation_action -- is itself SECURITY
-- DEFINER, so each reaches this function as the owner and is unaffected by the
-- revoke. Verified after apply by calling broadcast_notification as
-- `authenticated`: it still delivers.
-- ---------------------------------------------------------------------------
do $rev$
declare
  v_name text;
  v_sig text;
begin
  -- (name, identity arguments) pairs that are safe to close by revoke.
  for v_name, v_sig in
    select * from (values
      ('send_notification', 'uuid,text,text,text,jsonb,text'),
      ('update_account_balances', 'uuid'),
      ('update_sso_session', 'uuid,uuid,text,text,text,text,integer'),
      ('bootstrap_business', 'text,text,text,text')
    ) as t(n, s)
  loop
    -- Match on the TYPE list, not pg_get_function_identity_arguments: that
    -- function renders parameter NAMES as well ("p_user_id uuid, ..."), so an
    -- equality test against a bare type list never matches and the revoke is
    -- silently skipped. format_type over proargtypes is name-independent.
    if exists (
      select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and p.proname = v_name
         and (select string_agg(format_type(a, null), ',' order by ord)
                from unnest(p.proargtypes) with ordinality as u(a, ord)) = v_sig
    ) then
      execute format(
        'revoke execute on function public.%I(%s) from public, anon, authenticated',
        v_name, v_sig
      );
      raise notice 'revoked execute on %.%(%)', 'public', v_name, v_sig;
    else
      raise notice 'absent, skipped: %.%(%)', 'public', v_name, v_sig;
    end if;
  end loop;
end
$rev$;

-- ---------------------------------------------------------------------------
-- Fail closed: assert the outcome.
-- ---------------------------------------------------------------------------
do $assert2$
declare
  v_bad text[] := '{}';
  v_rec text;
  v_sig text;
  v_anon boolean;
  v_auth boolean;
begin
  -- advance_migration must now carry the membership guard.
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'advance_migration'
       and p.prosrc not ilike '%get_current_staff%'
  ) then
    v_bad := v_bad || 'advance_migration';
  end if;

  -- The four revoked functions must be unreachable for anon AND authenticated.
  for v_rec, v_sig in
    select * from (values
      ('send_notification', 'uuid,text,text,text,jsonb,text'),
      ('update_account_balances', 'uuid'),
      ('update_sso_session', 'uuid,uuid,text,text,text,text,integer'),
      ('bootstrap_business', 'text,text,text,text')
    ) as t(n, s)
  loop
    select has_function_privilege('anon', p.oid, 'EXECUTE'),
           has_function_privilege('authenticated', p.oid, 'EXECUTE')
      into v_anon, v_auth
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = v_rec
       and (select string_agg(format_type(a, null), ',' order by ord)
              from unnest(p.proargtypes) with ordinality as u(a, ord)) = v_sig;

    if v_anon is true or v_auth is true then
      v_bad := v_bad || format('%s(%s) still executable', v_rec, v_sig);
    end if;
  end loop;

  if array_length(v_bad, 1) > 0 then
    raise exception 'residual writer closure incomplete: %',
      array_to_string(v_bad, '; ');
  end if;

  raise notice 'residual writer closure: assertions passed';
end
$assert2$;
