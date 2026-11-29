-- Align the payment and entitlement schema with the RPCs that write to it.
--
-- Three independent schema/consumer mismatches were found by replaying the full
-- 479-migration chain into a clean database and then executing the RPCs:
--
--  1. payments.idempotency_key does not exist, but BOTH settlement RPCs
--     (settle_verified_paystack_payment, settle_verified_paddle_subscription)
--     insert it and use `on conflict (business_id, idempotency_key) where
--     idempotency_key is not null`. Without the column the insert raises 42703,
--     so a verified payment can never be recorded.
--     (The idempotency_key in 20260821170000 belongs to a different table,
--      subscription_provider_attempts, not payments.)
--
--  2. payments.reconciled_at / payments.reconciled_by do not exist, but
--     reconcile_invoice_payment (20261021002500) updates both.
--
--  3. business_entitlements.feature was promoted to NOT NULL by
--     20261008200500_shadowed_column_repair, which set NOT NULL on every listed
--     column that had no NULLs at repair time (the table is empty during a fresh
--     replay, so the check trivially passed). But the column is vestigial:
--     028_business_entitlements declares this table as one row per business
--     with a `features` JSONB, the table carries UNIQUE(business_id), and
--     nothing reads `feature`. The sync trigger
--     sync_entitlement_from_subscription inserts only
--     (business_id, plan, features, updated_at), so with NOT NULL in force a
--     successful payment settles its ledger rows and then fails to activate the
--     subscription (23502).
--
-- Minimal, forward-only, idempotent repair. No data is destroyed and no
-- privilege is widened.

-- ---------- 1 & 2: payments columns the settlement and reconciliation RPCs write
ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS idempotency_key TEXT;
ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS reconciled_at TIMESTAMPTZ;
ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS reconciled_by UUID;

-- The settlement RPCs infer a partial unique index from
--   on conflict (business_id, idempotency_key) where idempotency_key is not null
-- so the index predicate must match exactly.
CREATE UNIQUE INDEX IF NOT EXISTS payments_business_idempotency_key_key
  ON public.payments (business_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_payments_reconciled_at
  ON public.payments (reconciled_at)
  WHERE reconciled_at IS NULL;

-- ---------- 3: the vestigial NOT NULL that blocks subscription activation
ALTER TABLE public.business_entitlements ALTER COLUMN feature DROP NOT NULL;

COMMENT ON COLUMN public.payments.idempotency_key IS
  'Provider-scoped settlement idempotency key (e.g. paystack:<reference>). Enforced unique per business by payments_business_idempotency_key_key.';
COMMENT ON COLUMN public.business_entitlements.feature IS
  'Vestigial per-feature column from 998_create_all_missing_tables. Canonical entitlement model is one row per business (UNIQUE(business_id)) with a features JSONB; kept nullable for compatibility only.';
