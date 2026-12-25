-- Account-deletion lifecycle safety and recovery regression.
-- Exercise the real requester RPC and service-role processor against persisted
-- rows; source-text assertions alone cannot prove the queue behaves correctly.
BEGIN;

-- Isolate the queue inside this transaction. ROLLBACK restores prior fixtures.
UPDATE public.account_deletion_requests
SET status = 'cancelled'
WHERE status IN ('requested', 'in_review');

DELETE FROM public.account_deletion_requests
WHERE user_id IN (
  'cc000000-0000-4000-8000-000000000101',
  'cc000000-0000-4000-8000-000000000102',
  'cc000000-0000-4000-8000-000000000103'
);
DELETE FROM public.staff
WHERE id IN (
  'dd000000-0000-4000-8000-000000000101',
  'dd000000-0000-4000-8000-000000000102',
  'dd000000-0000-4000-8000-000000000103'
);
DELETE FROM public.organization_legal_holds
WHERE organization_id = 'aa000000-0000-4000-8000-000000000101';
DELETE FROM public.privacy_processing_runs
WHERE organization_id = 'aa000000-0000-4000-8000-000000000101';
DELETE FROM public.organization_data_retention_policies
WHERE organization_id = 'aa000000-0000-4000-8000-000000000101';
DELETE FROM public.businesses
WHERE id IN (
  'bb000000-0000-4000-8000-000000000101',
  'bb000000-0000-4000-8000-000000000102'
);
DELETE FROM public.organizations
WHERE id = 'aa000000-0000-4000-8000-000000000101';

INSERT INTO public.organizations (id, name)
VALUES ('aa000000-0000-4000-8000-000000000101', 'DeletionLifecycleCI');

INSERT INTO public.businesses (id, name, organization_id)
VALUES
  ('bb000000-0000-4000-8000-000000000101', 'SoleOwnerCI', 'aa000000-0000-4000-8000-000000000101'),
  ('bb000000-0000-4000-8000-000000000102', 'SuccessorOwnerCI', 'aa000000-0000-4000-8000-000000000101');

INSERT INTO public.organization_data_retention_policies (
  organization_id, retention_days, deletion_grace_days,
  export_window_days, processing_enabled
) VALUES (
  'aa000000-0000-4000-8000-000000000101', 3650, 0, 30, TRUE
);

INSERT INTO public.staff (id, business_id, user_id, name, email, role, active)
VALUES
  ('dd000000-0000-4000-8000-000000000101', 'bb000000-0000-4000-8000-000000000101',
   'cc000000-0000-4000-8000-000000000102', 'Sole Owner', 'sole@deletion.test', 'owner', TRUE),
  ('dd000000-0000-4000-8000-000000000102', 'bb000000-0000-4000-8000-000000000102',
   'cc000000-0000-4000-8000-000000000103', 'Eligible Owner', 'eligible@deletion.test', 'owner', TRUE),
  ('dd000000-0000-4000-8000-000000000103', 'bb000000-0000-4000-8000-000000000102',
   'cc000000-0000-4000-8000-000000000104', 'Successor Admin', 'successor@deletion.test', 'admin', TRUE);

-- These requests are submitted through the same authenticated RPC the UI uses.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"cc000000-0000-4000-8000-000000000101","role":"authenticated"}', TRUE);
SELECT public.request_account_deletion('CI: unlinked account must enter manual review');

SELECT set_config('request.jwt.claims',
  '{"sub":"cc000000-0000-4000-8000-000000000102","role":"authenticated"}', TRUE);
SELECT public.request_account_deletion('CI: sole owner must transfer ownership');

SELECT set_config('request.jwt.claims',
  '{"sub":"cc000000-0000-4000-8000-000000000103","role":"authenticated"}', TRUE);
SELECT public.request_account_deletion('CI: eligible account with successor owner');

RESET ROLE;

-- The processor must run as the service role, and the JWT role claim must agree.
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', TRUE);

DO $lifecycle$
DECLARE
  v_claimed integer;
  v_unlinked public.account_deletion_requests;
  v_sole public.account_deletion_requests;
  v_eligible public.account_deletion_requests;
  v_reclaimed integer;
BEGIN
  SELECT count(*) INTO v_claimed
  FROM public.claim_account_deletion_requests(25);

  IF v_claimed <> 1 THEN
    RAISE EXCEPTION 'expected only the eligible request to be claimed; got %', v_claimed;
  END IF;

  SELECT * INTO v_unlinked
  FROM public.account_deletion_requests
  WHERE user_id = 'cc000000-0000-4000-8000-000000000101';
  IF v_unlinked.status <> 'requested'
     OR v_unlinked.resolution_note NOT ILIKE '%no active business membership%' THEN
    RAISE EXCEPTION 'unlinked account was not retained for explicit manual review: %', row_to_json(v_unlinked);
  END IF;

  SELECT * INTO v_sole
  FROM public.account_deletion_requests
  WHERE user_id = 'cc000000-0000-4000-8000-000000000102';
  IF v_sole.status <> 'requested'
     OR v_sole.resolution_note NOT ILIKE '%transfer business ownership%' THEN
    RAISE EXCEPTION 'sole-owner request was not deferred for ownership transfer: %', row_to_json(v_sole);
  END IF;

  SELECT * INTO v_eligible
  FROM public.account_deletion_requests
  WHERE user_id = 'cc000000-0000-4000-8000-000000000103';
  IF v_eligible.status <> 'in_review' OR v_eligible.processing_started_at IS NULL THEN
    RAISE EXCEPTION 'eligible request was not claimed with a processing lease: %', row_to_json(v_eligible);
  END IF;

  -- Simulate a worker crash after claiming, then remove the successor owner.
  -- A stale lease that is no longer eligible must return to requested with an
  -- explicit ownership note instead of remaining stuck in_review.
  DELETE FROM public.staff
  WHERE id = 'dd000000-0000-4000-8000-000000000103';

  UPDATE public.account_deletion_requests
  SET processing_started_at = now() - interval '16 minutes'
  WHERE id = v_eligible.id;

  SELECT count(*) INTO v_reclaimed
  FROM public.claim_account_deletion_requests(25);
  IF v_reclaimed <> 0 THEN
    RAISE EXCEPTION 'stale request without a successor must not be reclaimed; got %', v_reclaimed;
  END IF;

  SELECT * INTO v_eligible
  FROM public.account_deletion_requests
  WHERE id = v_eligible.id;
  IF v_eligible.status <> 'requested'
     OR v_eligible.processing_started_at IS NOT NULL
     OR v_eligible.resolution_note NOT ILIKE '%transfer business ownership%' THEN
    RAISE EXCEPTION 'stale in_review request without successor was not released for manual review: %', row_to_json(v_eligible);
  END IF;

  -- Restore the successor; the same request should become eligible again.
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, active)
  VALUES (
    'dd000000-0000-4000-8000-000000000103',
    'bb000000-0000-4000-8000-000000000102',
    'cc000000-0000-4000-8000-000000000104',
    'Successor Admin', 'successor@deletion.test', 'admin', TRUE
  );

  SELECT count(*) INTO v_reclaimed
  FROM public.claim_account_deletion_requests(25);
  IF v_reclaimed <> 1 THEN
    RAISE EXCEPTION 'request was not reclaimed after successor ownership was restored; got %', v_reclaimed;
  END IF;

  PERFORM public.finalize_account_deletion(
    v_eligible.id, TRUE, 'CI: simulated Auth deletion confirmed'
  );

  SELECT * INTO v_eligible
  FROM public.account_deletion_requests
  WHERE id = v_eligible.id;
  IF v_eligible.status <> 'completed' OR v_eligible.processing_started_at IS NOT NULL THEN
    RAISE EXCEPTION 'successful finalization did not complete and clear lease: %', row_to_json(v_eligible);
  END IF;

  -- A retry after a lost response must be harmless.
  PERFORM public.finalize_account_deletion(
    v_eligible.id, TRUE, 'CI: idempotent completion replay'
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.account_deletion_requests
    WHERE id = v_eligible.id AND status = 'completed'
  ) THEN
    RAISE EXCEPTION 'idempotent completion replay changed the completed state';
  END IF;
END;
$lifecycle$;

RESET ROLE;
ROLLBACK;
