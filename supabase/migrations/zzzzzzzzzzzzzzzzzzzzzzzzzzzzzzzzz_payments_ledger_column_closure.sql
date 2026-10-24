-- Fix: verified payments could not be recorded, and invoice reconciliation
-- aborted.
--
-- THE DEFECT
-- Three columns that the money path writes are absent from public.payments.
-- Nothing created them, and nothing surfaced the failure until the write ran:
--
--   idempotency_key  -- written by BOTH settlement RPCs
--       public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)
--       public.settle_verified_paddle_subscription(...)
--     Each INSERTs it, ON CONFLICTs on it, and then re-reads the row by it to
--     decide whether the accounting reference is consistent.
--
--   reconciled_at, reconciled_by  -- written by public.reconcile_invoice_payment(uuid)
--
-- MEASURED (fresh chain):
--   select public.settle_verified_paystack_payment(...)
--     -> ERROR 42703 column "idempotency_key" of relation "payments" does not exist
--   select public.reconcile_invoice_payment(...)
--     -> ERROR 42703 column "reconciled_at" does not exist
--
-- The consequence is worse than a failed assertion. A payment that Paystack has
-- already captured could not be written to the ledger, so the customer was
-- charged and the settlement RPC raised instead of recording it. The reconcile
-- path likewise could not mark a payment as reconciled, which is what the
-- allocation/overpayment state depends on.
--
-- WHY ADD COLUMNS RATHER THAN REWRITE THE RPCs
-- The RPCs' design is sound: an idempotency key is exactly the right way to make
-- a provider callback safe to replay, and reconciliation timestamps are the
-- right way to record who cleared a payment. The schema was simply missing the
-- columns the design already assumed. Adding them is the smaller, safer change
-- and it preserves the intent of the settlement logic rather than inventing a
-- weaker one.
--
-- WHY THE UNIQUE INDEX MATTERS
-- `on conflict (business_id, idempotency_key) where idempotency_key is not null`
-- can only be inferred by PostgreSQL if a matching partial unique index exists.
-- Without it the INSERT raises "there is no unique or exclusion constraint
-- matching the ON CONFLICT specification" - a second, independent failure that
-- would appear only after the column existed. The index predicate is written to
-- match the ON CONFLICT predicate exactly.
--
-- Idempotent: ADD COLUMN IF NOT EXISTS and CREATE UNIQUE INDEX IF NOT EXISTS.
--
-- ORDERING: sorts after 998 and after both settlement migrations, so the columns
-- exist before any replay of those files and cannot be re-shadowed.

DO $fix$
BEGIN
  IF to_regclass('public.payments') IS NULL THEN
    RETURN;
  END IF;

  ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS idempotency_key text;
  ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS reconciled_at timestamptz;
  ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS reconciled_by uuid;
END $fix$;

-- Partial unique index that the settlement RPCs' ON CONFLICT inference needs.
-- Partial so the many legitimate rows without a provider idempotency key are
-- unconstrained: `idempotency_key is not null` matches the ON CONFLICT clause
-- exactly, which is what PostgreSQL requires to infer the index.
DO $idx$
BEGIN
  IF to_regclass('public.payments') IS NULL THEN
    RETURN;
  END IF;

  CREATE UNIQUE INDEX IF NOT EXISTS uq_payments_business_idempotency_key
    ON public.payments (business_id, idempotency_key)
    WHERE idempotency_key IS NOT NULL;
END $idx$;

-- Assert the money path is actually writable. This performs the same INSERT the
-- settlement RPCs perform, including the ON CONFLICT clause that depends on the
-- index, so a regression fails here instead of when a customer's captured
-- payment is being recorded.
DO $verify$
DECLARE
  v_org uuid := gen_random_uuid();
  v_biz uuid := gen_random_uuid();
  v_key text := 'verify:' || gen_random_uuid()::text;
  v_seen int;
BEGIN
  IF to_regclass('public.payments') IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.organizations(id, name) VALUES (v_org, 'payments-column-probe');
  INSERT INTO public.businesses(id, name, organization_id) VALUES (v_biz, 'payments-column-probe', v_org);

  BEGIN
    INSERT INTO public.payments (
      business_id, date, amount, type, method, description, reference, status,
      allocation_status, provider, currency, provider_reference,
      payment_type, payment_method, idempotency_key
    ) VALUES (
      v_biz, current_date, 100, 'income', 'paystack', 'probe', 'probe-ref', 'completed',
      'unallocated', 'paystack', 'NGN', 'probe-ref',
      'receive', 'paystack', v_key
    )
    ON CONFLICT (business_id, idempotency_key) WHERE idempotency_key IS NOT NULL
    DO NOTHING;

    -- Replay: the conflict clause must absorb the duplicate rather than raise.
    INSERT INTO public.payments (
      business_id, date, amount, type, method, description, reference, status,
      allocation_status, provider, currency, provider_reference,
      payment_type, payment_method, idempotency_key
    ) VALUES (
      v_biz, current_date, 100, 'income', 'paystack', 'probe', 'probe-ref', 'completed',
      'unallocated', 'paystack', 'NGN', 'probe-ref',
      'receive', 'paystack', v_key
    )
    ON CONFLICT (business_id, idempotency_key) WHERE idempotency_key IS NOT NULL
    DO NOTHING;

    SELECT count(*) INTO v_seen FROM public.payments WHERE idempotency_key = v_key;
    IF v_seen <> 1 THEN
      RAISE EXCEPTION
        'idempotent settlement replay produced % rows (expected exactly 1)', v_seen;
    END IF;

    -- The reconcile path's columns must accept an update.
    UPDATE public.payments
       SET reconciled_at = now(), reconciled_by = NULL, allocation_status = 'allocated'
     WHERE idempotency_key = v_key;
  EXCEPTION
    WHEN undefined_column OR undefined_object THEN
      RAISE EXCEPTION 'payments money path still unwritable: % (%)', sqlerrm, sqlstate;
  END;

  DELETE FROM public.payments WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;
END $verify$;
