-- Data-subject rights: account deletion requests.
--
-- WHY THIS EXISTS
-- src/pages/Profile.tsx has rendered a full "Delete account" flow — typed
-- DELETE confirmation, submitting state, status read-back — reading
-- public.account_deletion_requests and calling public.request_account_deletion.
-- Neither object existed in any migration, so the button submitted to nothing
-- and the status query always returned an error. A user was shown a destructive
-- data-subject-rights control that could not perform the action. This is the
-- backend the UI always assumed.
--
-- WHY A REQUEST AND NOT AN IMMEDIATE DELETE
-- Deleting a person's account is not the same as deleting a business's records.
-- A business's invoices, transactions and audit trail are retained under lawful
-- retention and legal-hold rules, and a staff member may be the last owner of a
-- business. So this records an explicit, auditable DATA-SUBJECT REQUEST for the
-- privacy control plane to action; it never cascades a destructive delete from
-- the client. The RPC reports honestly which case applies, so the UI never
-- implies data was erased when it was only scheduled.

-- ---------------------------------------------------------------------------
-- 1. Request register
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.account_deletion_requests (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL,
  -- Captured so a privacy operator can identify the requester without a join
  -- after the auth row is gone.
  email          TEXT,
  business_id    UUID REFERENCES public.businesses(id) ON DELETE SET NULL,
  status         TEXT NOT NULL DEFAULT 'requested',
  reason         TEXT,
  -- Honest classification of what the request can and cannot erase. Set by the
  -- RPC, never supplied by the client.
  scope          JSONB NOT NULL DEFAULT '{}'::jsonb,
  requested_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  processed_at   TIMESTAMPTZ,
  processed_by   UUID,
  resolution_note TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT account_deletion_requests_status_check
    CHECK (status IN ('requested','in_review','completed','rejected','cancelled'))
);

-- One open request per user: re-tapping the button must not queue duplicates.
-- Created after the additive column repair below, because on a pre-existing
-- differently-shaped table user_id / status may not exist yet at this point.

-- The live database already answers on account_deletion_requests and
-- request_account_deletion (verified over PostgREST) but no migration in this
-- repository ever defined them — the same deployed-but-not-in-repo drift this
-- codebase has hit before. CREATE TABLE IF NOT EXISTS is a silent no-op there,
-- so every column the RPC depends on is also asserted additively. Against a
-- table that already has a different shape this brings it up to the canonical
-- contract instead of leaving the RPC to fail at call time.
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS user_id UUID;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS email TEXT;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS business_id UUID;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS status TEXT;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS reason TEXT;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS scope JSONB DEFAULT '{}'::jsonb;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS requested_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS processed_at TIMESTAMPTZ;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS processed_by UUID;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS resolution_note TEXT;
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.account_deletion_requests ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

UPDATE public.account_deletion_requests SET scope = '{}'::jsonb WHERE scope IS NULL;

-- A pre-existing table may already carry a narrower status CHECK (the old
-- hand-built shape) under a name we cannot predict. Drop every CHECK constraint
-- that constrains the status column, whatever it is called, then re-add the
-- canonical superset. A narrower legacy CHECK would otherwise silently block
-- the in_review/completed transitions the privacy control plane needs.
DO $do$
DECLARE c RECORD;
BEGIN
  FOR c IN
    SELECT con.conname
    FROM pg_constraint con
    JOIN pg_class rel ON rel.oid = con.conrelid
    JOIN pg_namespace nsp ON nsp.oid = rel.relnamespace
    WHERE nsp.nspname = 'public'
      AND rel.relname = 'account_deletion_requests'
      AND con.contype = 'c'
      AND pg_get_constraintdef(con.oid) ILIKE '%status%'
  LOOP
    EXECUTE format('ALTER TABLE public.account_deletion_requests DROP CONSTRAINT %I', c.conname);
  END LOOP;
END
$do$;

UPDATE public.account_deletion_requests
SET status = 'requested'
WHERE status IS NULL
   OR status NOT IN ('requested','in_review','completed','rejected','cancelled');

ALTER TABLE public.account_deletion_requests
  ADD CONSTRAINT account_deletion_requests_status_check
  CHECK (status IN ('requested','in_review','completed','rejected','cancelled'));

CREATE INDEX IF NOT EXISTS account_deletion_requests_user_recent
  ON public.account_deletion_requests (user_id, requested_at DESC);

-- Uniqueness of the OPEN request is enforced only now that user_id and status
-- are guaranteed to exist, on both a fresh and a pre-existing table.
CREATE UNIQUE INDEX IF NOT EXISTS account_deletion_requests_one_open_per_user
  ON public.account_deletion_requests (user_id)
  WHERE status IN ('requested','in_review');

-- updated_at maintenance. Kept local so this migration does not depend on
-- whichever update_updated_at variant a given database happens to carry.
CREATE OR REPLACE FUNCTION public.touch_account_deletion_requests()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS account_deletion_requests_touch ON public.account_deletion_requests;
CREATE TRIGGER account_deletion_requests_touch
  BEFORE UPDATE ON public.account_deletion_requests
  FOR EACH ROW EXECUTE FUNCTION public.touch_account_deletion_requests();

-- ---------------------------------------------------------------------------
-- 2. RLS — a requester sees only their own request; only the service role writes
-- ---------------------------------------------------------------------------
ALTER TABLE public.account_deletion_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS account_deletion_requests_select_own ON public.account_deletion_requests;
CREATE POLICY account_deletion_requests_select_own
  ON public.account_deletion_requests
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

-- Deliberately NO INSERT/UPDATE/DELETE policy for authenticated: writes flow
-- exclusively through the SECURITY DEFINER RPC below, which is what lets the
-- server set status='requested', derive `scope`, and stamp business_id. A
-- client-writable status column would let a caller mark their own request
-- 'completed' and fabricate a privacy outcome.

REVOKE ALL ON public.account_deletion_requests FROM anon;
REVOKE INSERT, UPDATE, DELETE ON public.account_deletion_requests FROM authenticated;
GRANT SELECT ON public.account_deletion_requests TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. request_account_deletion — the RPC the UI already calls
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.request_account_deletion(
  p_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user_id     UUID := auth.uid();
  v_email       TEXT;
  v_business_id UUID;
  v_owner_of    INT := 0;
  v_open        public.account_deletion_requests;
  v_row         public.account_deletion_requests;
  v_scope       JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  -- The caller's own email; never a client-supplied value.
  SELECT u.email INTO v_email FROM auth.users u WHERE u.id = v_user_id;

  -- Membership context, if any. A user with no staff row (abandoned
  -- onboarding, or an account already offboarded) can still request deletion.
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.user_id = v_user_id
  ORDER BY s.created_at NULLS LAST
  LIMIT 1;

  -- How many businesses would be left without an owner. This is the fact that
  -- decides whether we can promise an immediate personal-data erase or must
  -- route the request through ownership transfer first.
  IF v_business_id IS NOT NULL THEN
    SELECT COUNT(*) INTO v_owner_of
    FROM public.businesses b
    WHERE b.id = v_business_id
      AND NOT EXISTS (
        SELECT 1 FROM public.staff s2
        WHERE s2.business_id = b.id
          AND s2.role IN ('owner','admin')
          AND s2.user_id <> v_user_id
          AND COALESCE(s2.active, TRUE) IS TRUE
      );
  END IF;

  SELECT * INTO v_open
  FROM public.account_deletion_requests r
  WHERE r.user_id = v_user_id
    AND r.status IN ('requested','in_review')
  ORDER BY r.requested_at DESC
  LIMIT 1;

  -- Idempotent: re-requesting returns the pending request instead of nesting a
  -- second one, so the UI's status read-back stays truthful.
  IF FOUND THEN
    RETURN jsonb_build_object(
      'ok', TRUE,
      'status', v_open.status,
      'request_id', v_open.id,
      'requested_at', v_open.requested_at,
      'already_pending', TRUE,
      'scope', v_open.scope,
      'message', 'A deletion request is already pending for this account.'
    );
  END IF;

  v_scope := jsonb_build_object(
    'personal_account_data', 'scheduled_for_deletion',
    'organization_owned_records', 'retained_under_retention_policy',
    'sole_owner_of_business', v_owner_of > 0,
    'requires_ownership_transfer', v_owner_of > 0,
    'note', CASE
      WHEN v_owner_of > 0 THEN
        'You are the only owner of a business. Personal account data is scheduled '
        'for deletion, but the business must have a new owner before the account '
        'can be closed; business records are retained under the retention policy.'
      ELSE
        'Personal account data is scheduled for deletion. Organization-owned '
        'records are retained under the retention policy and legal-hold rules.'
    END
  );

  INSERT INTO public.account_deletion_requests (
    user_id, email, business_id, status, reason, scope
  ) VALUES (
    v_user_id, v_email, v_business_id, 'requested',
    NULLIF(btrim(COALESCE(p_reason, '')), ''), v_scope
  )
  RETURNING * INTO v_row;

  -- Best-effort operational visibility. A telemetry failure must never fail a
  -- data-subject request, so this is isolated.
  BEGIN
    PERFORM public.emit_business_event(
      v_business_id, 'account_deletion_requested',
      'account_deletion_request', v_row.id,
      jsonb_build_object('request_id', v_row.id, 'sole_owner_of_business', v_owner_of > 0),
      '[]'::jsonb, 'user', v_user_id
    );
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'status', v_row.status,
    'request_id', v_row.id,
    'requested_at', v_row.requested_at,
    'already_pending', FALSE,
    'scope', v_scope,
    'message', 'Deletion request received.'
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. cancel_account_deletion — the other half of a real control
-- ---------------------------------------------------------------------------
-- A request a user cannot withdraw is not a user-facing control. Only the
-- requester may cancel, and only while the request is still open.
CREATE OR REPLACE FUNCTION public.cancel_account_deletion()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_row     public.account_deletion_requests;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  UPDATE public.account_deletion_requests
  SET status = 'cancelled', resolution_note = 'Withdrawn by the account holder.'
  WHERE user_id = v_user_id
    AND status IN ('requested','in_review')
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', FALSE, 'status', NULL,
      'message', 'No pending deletion request to cancel.');
  END IF;

  RETURN jsonb_build_object('ok', TRUE, 'status', v_row.status,
    'request_id', v_row.id, 'message', 'Deletion request withdrawn.');
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Privacy-control-plane reader (operator-scoped)
-- ---------------------------------------------------------------------------
-- Processing requests requires the service role. If this database carries the
-- Riverways admin allowlist, expose the queue to those operators too; otherwise
-- the function is simply not created and the service role remains the path.
DO $do$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'is_riverways_admin'
  ) THEN
    EXECUTE $fn$
      CREATE OR REPLACE FUNCTION public.riverways_account_deletion_queue(
        p_status TEXT DEFAULT NULL,
        p_limit  INT  DEFAULT 100
      )
      RETURNS JSONB
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = public, pg_temp
      AS $body$
      DECLARE
        v_rows JSONB;
      BEGIN
        IF NOT public.is_riverways_admin() THEN
          RETURN jsonb_build_object('authorized', FALSE, 'requests', '[]'::jsonb);
        END IF;

        SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.requested_at), '[]'::jsonb)
        INTO v_rows
        FROM (
          SELECT r.id, r.user_id, r.email, r.business_id, r.status, r.reason,
                 r.scope, r.requested_at, r.processed_at, r.resolution_note
          FROM public.account_deletion_requests r
          WHERE (p_status IS NULL OR r.status = p_status)
          ORDER BY r.requested_at
          LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 100), 500))
        ) t;

        RETURN jsonb_build_object('authorized', TRUE, 'requests', v_rows);
      END;
      $body$;
    $fn$;
  END IF;
END;
$do$;

-- ---------------------------------------------------------------------------
-- 6. Privileges
-- ---------------------------------------------------------------------------
DO $do$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION public.request_account_deletion(TEXT) FROM PUBLIC';
  EXECUTE 'REVOKE ALL ON FUNCTION public.cancel_account_deletion() FROM PUBLIC';
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.request_account_deletion(TEXT) TO authenticated';
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.cancel_account_deletion() TO authenticated';
  -- anon has no account to delete, and auth.uid() would be NULL anyway.
  EXECUTE 'REVOKE ALL ON FUNCTION public.request_account_deletion(TEXT) FROM anon';
  EXECUTE 'REVOKE ALL ON FUNCTION public.cancel_account_deletion() FROM anon';
EXCEPTION WHEN undefined_function THEN NULL;
END;
$do$;

DO $do$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'riverways_account_deletion_queue'
  ) THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.riverways_account_deletion_queue(TEXT, INT) FROM PUBLIC';
    EXECUTE 'REVOKE ALL ON FUNCTION public.riverways_account_deletion_queue(TEXT, INT) FROM anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.riverways_account_deletion_queue(TEXT, INT) TO authenticated';
  END IF;
END;
$do$;

COMMENT ON TABLE public.account_deletion_requests IS
  'Data-subject account deletion requests. Written only by request_account_deletion(); a request is an auditable instruction to the privacy control plane, not a client-side destructive delete.';
COMMENT ON FUNCTION public.request_account_deletion(TEXT) IS
  'Records an idempotent database-subject deletion request for the authenticated caller and returns the honest scope (personal data scheduled; organisation-owned records retained).';
COMMENT ON FUNCTION public.cancel_account_deletion() IS
  'Withdraws the caller''s own pending deletion request. Only the requester may cancel, and only while open.';