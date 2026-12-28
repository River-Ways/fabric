-- Reject anonymous JWTs in the membership/role helpers.
--
-- ROOT CAUSE:
-- zz_rpc_role_authorization_closure.sql treated auth.uid()/JWT sub IS NULL as
-- an internal server session in both is_business_member() and
-- has_business_role(). Supabase anon JWTs carry role=anon but no sub, so they
-- were incorrectly classified as trusted internal callers. Consequently
-- assert_business_access() accepted an anonymous request because it delegates
-- to is_business_member().
--
-- Internal access is now limited to:
--   * an actually empty request.jwt.claims object (triggers, migrations, cron
--     contexts that carry no JWT), or
--   * an explicit role=service_role JWT (trusted server-side Edge Functions).
-- Every other non-empty claims object, including role=anon with no sub, must
-- satisfy the normal business membership / staff-role check.
--
-- This migration sorts after the 23-z link_entities reassertion and changes
-- only authorization helper definitions. Existing function ACLs are retained
-- by CREATE OR REPLACE. No production database is modified by this commit.

CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
AS $fn$
  WITH request_claims AS (
    SELECT coalesce(
      nullif(current_setting('request.jwt.claims', true), ''),
      '{}'
    )::jsonb AS claims
  )
  SELECT
    request_claims.claims = '{}'::jsonb
    OR request_claims.claims->>'role' = 'service_role'
    OR EXISTS (
      SELECT 1
      FROM public.get_current_accessible_businesses() ab
      WHERE ab.business_id = p_business_id
    )
  FROM request_claims;
$fn$;

CREATE OR REPLACE FUNCTION public.has_business_role(p_business_id uuid, p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
AS $fn$
  WITH request_claims AS (
    SELECT coalesce(
      nullif(current_setting('request.jwt.claims', true), ''),
      '{}'
    )::jsonb AS claims
  )
  SELECT
    request_claims.claims = '{}'::jsonb
    OR request_claims.claims->>'role' = 'service_role'
    OR EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = p_business_id
        AND cs.role = ANY(p_roles)
    )
  FROM request_claims;
$fn$;

DO $assert$
DECLARE
  v_member_source text;
  v_role_source text;
BEGIN
  SELECT prosrc INTO v_member_source
  FROM pg_proc
  WHERE oid = 'public.is_business_member(uuid)'::regprocedure;

  SELECT prosrc INTO v_role_source
  FROM pg_proc
  WHERE oid = 'public.has_business_role(uuid,text[])'::regprocedure;

  IF v_member_source ILIKE '%->> ''sub'') IS NULL%' THEN
    RAISE EXCEPTION 'is_business_member still uses the unsafe NULL-sub internal bypass';
  END IF;

  IF v_role_source ILIKE '%->> ''sub'') IS NULL%' THEN
    RAISE EXCEPTION 'has_business_role still uses the unsafe NULL-sub internal bypass';
  END IF;

  IF v_member_source NOT ILIKE '%service_role%' OR v_role_source NOT ILIKE '%service_role%' THEN
    RAISE EXCEPTION 'membership and role helpers must preserve explicit service_role access';
  END IF;
END;
$assert$;
