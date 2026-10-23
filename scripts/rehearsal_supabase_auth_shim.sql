-- Faithful Supabase auth shim for isolated rehearsals.
--
-- These definitions are copied verbatim from the production catalog (read-only
-- query of pg_get_functiondef). They must not be paraphrased.
--
-- Why this file exists: an earlier rehearsal shim implemented auth.uid() as
--
--   SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid
--
-- which reads only the singular `request.jwt.claim.sub`. Real Supabase also
-- accepts the whole claims object and extracts `sub`:
--
--   coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''),
--            (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'))
--
-- Tests that set `request.jwt.claims` (the modern form) therefore authenticated
-- as nobody under the old shim. That produced a FALSE FAILURE: tenant-isolation
-- test 49 reported "tenant A member could not read their own service (RLS
-- regression)" when the application was correct and the environment was wrong.
--
-- An unfaithful shim is a certification risk in both directions: it can hide a
-- real defect (false pass) or invent one (false fail). These match production.

CREATE SCHEMA IF NOT EXISTS auth;

CREATE OR REPLACE FUNCTION auth.jwt()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
AS $function$
  select
    coalesce(
        nullif(current_setting('request.jwt.claim', true), ''),
        nullif(current_setting('request.jwt.claims', true), '')
    )::jsonb
$function$;

CREATE OR REPLACE FUNCTION auth.role()
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select
  coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role')
  )::text
$function$;

CREATE OR REPLACE FUNCTION auth.uid()
 RETURNS uuid
 LANGUAGE sql
 STABLE
AS $function$
  select
  coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid
$function$;
