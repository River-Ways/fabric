-- ============================================
-- Invite acceptance was impossible: invites.used_at never existed
-- ============================================
-- `accept_invite` (20260914171401_security_harden_invite_token_entrypoints_v1)
-- is the ONLY path by which an invited employee joins a business. It ends with:
--
--     UPDATE public.invites SET used=true, used_at=now() WHERE id=... AND used=false;
--
-- but no migration ever creates `invites.used_at`. 001 creates the table without
-- it; the three earlier `accept_invite` revisions write only `used`. So the
-- UPDATE raises `42703 column "used_at" of relation "invites" does not exist`
-- and the whole transaction aborts.
--
-- Confirmed on live production:
--   select used_at from invites -> 42703 "column invites.used_at does not exist"
--
-- Effect: every invite redemption fails for every business, and the employee
-- journey — invite → join → personal workspace — cannot start. The frontend
-- surfaces it honestly (`Join.tsx` shows the RPC error), so nothing is
-- silently corrupted; it simply cannot be done.
--
-- Additive and idempotent: adds the column the function already expects and
-- backfills it for invites already marked used, so acceptance history is not
-- lost. Sorts last (25 z's, one more than zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure)
-- so no later migration can redefine the table underneath it.
-- ============================================

BEGIN;

ALTER TABLE public.invites
  ADD COLUMN IF NOT EXISTS used_at TIMESTAMPTZ;

-- Invites already consumed have no recorded acceptance time. Backfill from the
-- closest honest signal rather than inventing one: a used invite was accepted
-- after it was created. Left NULL when created_at is also absent.
UPDATE public.invites
   SET used_at = created_at
 WHERE used = true
   AND used_at IS NULL
   AND created_at IS NOT NULL;

COMMENT ON COLUMN public.invites.used_at IS
  'When the invite was redeemed. Written by accept_invite; NULL until accepted.';

-- The column is written only by accept_invite (SECURITY DEFINER). Clients read
-- pending invites through the table, so SELECT stays; no client INSERT/UPDATE
-- grant is added here.
DO $grant$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT SELECT ON public.invites TO authenticated';
  END IF;
END
$grant$;

-- Self-asserting: fail loudly if the column the function needs is still absent.
DO $assert$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'invites' AND column_name = 'used_at'
  ) THEN
    RAISE EXCEPTION 'invites.used_at still missing after this migration';
  END IF;
END
$assert$;

COMMIT;
