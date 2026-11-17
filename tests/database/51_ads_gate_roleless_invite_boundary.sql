-- Ads Gate regression: invite overloads, invite-token RLS, roleless claims.
BEGIN;

DO $server_side$
BEGIN
  IF public.jwt_is_server_side_session() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'server-side session without JWT claims must remain authorized';
  END IF;
  IF public.is_business_member('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'no-JWT server-side membership path regressed';
  END IF;
END
$server_side$;

DO $legacy_rpc$
BEGIN
  IF to_regprocedure('public.accept_invite(text,uuid,text,text,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'legacy caller-controlled five-argument accept_invite still exists';
  END IF;
  IF to_regprocedure('public.accept_invite(text,text,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'legacy three-argument accept_invite still exists';
  END IF;
  IF has_function_privilege('anon', 'public.accept_invite(text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute canonical accept_invite';
  END IF;
  IF to_regprocedure('public.bootstrap_business(text,text,text,text)') IS NOT NULL
     AND (has_function_privilege('anon', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE')
       OR has_function_privilege('authenticated', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'legacy caller-controlled bootstrap_business remains client-executable';
  END IF;
  IF to_regprocedure('public.bootstrap_business(text,text,uuid)') IS NOT NULL
     AND has_function_privilege('anon', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute current bootstrap_business';
  END IF;
END
$legacy_rpc$;

DO $invite_policy$
DECLARE
  v_qual text;
BEGIN
  SELECT qual INTO v_qual
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'invites'
    AND policyname = 'invites_select_tenant_scoped';

  IF v_qual IS NULL THEN
    RAISE EXCEPTION 'tenant-scoped invite SELECT policy is missing';
  END IF;
  IF v_qual ILIKE '%OR TRUE%' THEN
    RAISE EXCEPTION 'invite SELECT policy contains a tautological OR TRUE';
  END IF;
  IF NOT (SELECT 'authenticated' = ANY(roles) FROM pg_policies
          WHERE schemaname = 'public' AND tablename = 'invites'
            AND policyname = 'invites_select_tenant_scoped') THEN
    RAISE EXCEPTION 'invite SELECT policy is not authenticated-only';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'invites'
      AND COALESCE(qual, '') ILIKE '%OR TRUE%'
  ) THEN
    RAISE EXCEPTION 'a tautological invite policy remains';
  END IF;
END
$invite_policy$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);

DO $roleless$
DECLARE
  v_business uuid := 'bbbbbbbb-0000-4000-8000-0000000000b2';
BEGIN
  IF public.jwt_is_server_side_session() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'roleless claims were misclassified as a server-side session';
  END IF;
  IF public.is_business_member(v_business) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'is_business_member accepted roleless claims';
  END IF;
  IF public.has_business_role(v_business, ARRAY['owner','admin']) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'has_business_role accepted roleless claims';
  END IF;
END
$roleless$;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000000099","role":"authenticated"}',
  true
);

DO $foreign_user$
DECLARE
  v_business uuid := 'bbbbbbbb-0000-4000-8000-0000000000b2';
BEGIN
  IF public.is_business_member(v_business) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'non-member authenticated subject was authorized for foreign business';
  END IF;
  IF public.has_business_role(v_business, ARRAY['owner','admin']) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'non-member authenticated subject received a business role';
  END IF;
END
$foreign_user$;

ROLLBACK;
