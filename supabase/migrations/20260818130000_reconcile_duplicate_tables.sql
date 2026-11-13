-- ============================================================================
-- Section 1 (Foundation) of the master readiness checklist:
--   "Reconcile duplicate tables. recurring_costs vs recurring_expenses,
--    payroll_items/payroll_runs vs payroll_entries/payroll_runs. Pick one per
--    concept, migrate data, drop the other."
--
-- Verified against reality (not the checklist's claim) before acting:
--   - recurring_costs: ZERO frontend consumers. recurring_expenses is used by
--     BusinessInfrastructure.tsx. → recurring_expenses is canonical.
--   - payroll_entries: ZERO frontend consumers. payroll_items is used by
--     Payroll.tsx. → payroll_items is canonical.
--
-- But payroll_entries had the BETTER design (GENERATED gross/net columns =
-- server-derived totals per §0.4, plus a UNIQUE(payroll_run_id, staff_id)
-- guard + a status state-machine). payroll_items lacked all three. So rather
-- than just dropping the duplicate, we bring that design INTO the canonical
-- table (payroll_items) so the §0.4 + data-integrity properties survive.
--
-- Payroll reconciliation is fail-closed and runs atomically inside one DO block.
-- Conflicts abort before source removal; verified source rows are archived.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. recurring_costs → drop (canonical = recurring_expenses)
--    No frontend consumer, no data to migrate. Drop policies/triggers first.
-- ----------------------------------------------------------------------------
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS recurring_costs_all ON public.recurring_costs';
EXCEPTION WHEN OTHERS THEN NULL; END $$;
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS recurring_costs_select ON public.recurring_costs';
EXCEPTION WHEN OTHERS THEN NULL; END $$;
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS recurring_costs_insert ON public.recurring_costs';
EXCEPTION WHEN OTHERS THEN NULL; END $$;
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS recurring_costs_update ON public.recurring_costs';
EXCEPTION WHEN OTHERS THEN NULL; END $$;
DO $$ BEGIN
  EXECUTE 'DROP POLICY IF EXISTS recurring_costs_delete ON public.recurring_costs';
EXCEPTION WHEN OTHERS THEN NULL; END $$;
-- Drop any audit triggers on the table before dropping it.
DO $$ BEGIN
  EXECUTE 'DROP TRIGGER IF EXISTS recurring_costs_audit ON public.recurring_costs';
EXCEPTION WHEN OTHERS THEN NULL; END $$;
DO $$ BEGIN
  EXECUTE 'DROP TRIGGER IF EXISTS recurring_costs_updated_at ON public.recurring_costs';
EXCEPTION WHEN OTHERS THEN NULL; END $$;
DO $$ BEGIN
  EXECUTE 'DROP TABLE IF EXISTS public.recurring_costs CASCADE';
EXCEPTION WHEN OTHERS THEN NULL; END $$;

COMMENT ON TABLE public.recurring_expenses IS 'Canonical recurring-cost table (Section 1 reconciliation). recurring_costs was a duplicate with zero frontend consumers — dropped; this is the one BusinessInfrastructure.tsx uses.';

-- ----------------------------------------------------------------------------
-- 2. payroll: canonical = payroll_items (Payroll.tsx uses it).
--    Reconcile payroll_entries without ever discarding the source table.
--    Any ambiguous duplicate or financial-total mismatch aborts this DO block.
--    On success, the source is renamed to a locked-down archive table.
-- ----------------------------------------------------------------------------

DO $payroll_reconciliation$
DECLARE
  v_source_exists boolean := to_regclass('public.payroll_entries') IS NOT NULL;
  v_archive_exists boolean := to_regclass('public.payroll_entries_legacy_archive') IS NOT NULL;
  v_duplicates bigint := 0;
  v_conflicts bigint := 0;
  v_mismatches bigint := 0;
  v_generation text;
  v_bad boolean;
BEGIN
  LOCK TABLE public.payroll_items IN ACCESS EXCLUSIVE MODE;

  IF v_source_exists THEN
    IF v_archive_exists THEN
      RAISE EXCEPTION
        'Payroll reconciliation stopped: both payroll_entries and payroll_entries_legacy_archive exist. Manual reconciliation is required; neither table was dropped.';
    END IF;

    LOCK TABLE public.payroll_entries IN ACCESS EXCLUSIVE MODE;

    -- Do not silently collapse duplicate payees in either table.
    SELECT count(*) INTO v_duplicates
    FROM (
      SELECT payroll_run_id, staff_id
      FROM public.payroll_items
      GROUP BY payroll_run_id, staff_id
      HAVING count(*) > 1
    ) d;
    IF v_duplicates > 0 THEN
      RAISE EXCEPTION
        'Payroll reconciliation stopped: payroll_items contains % duplicate (payroll_run_id, staff_id) groups.',
        v_duplicates;
    END IF;

    SELECT count(*) INTO v_duplicates
    FROM (
      SELECT payroll_run_id, staff_id
      FROM public.payroll_entries
      GROUP BY payroll_run_id, staff_id
      HAVING count(*) > 1
    ) d;
    IF v_duplicates > 0 THEN
      RAISE EXCEPTION
        'Payroll reconciliation stopped: payroll_entries contains % duplicate (payroll_run_id, staff_id) groups.',
        v_duplicates;
    END IF;

    -- A natural-key collision with a different row ID is ambiguous: never
    -- discard either pay item by using ON CONFLICT DO NOTHING.
    SELECT count(*) INTO v_conflicts
    FROM public.payroll_entries pe
    JOIN public.payroll_items pi
      ON pi.payroll_run_id = pe.payroll_run_id
     AND pi.staff_id = pe.staff_id
     AND pi.id <> pe.id;
    IF v_conflicts > 0 THEN
      RAISE EXCEPTION
        'Payroll reconciliation stopped: % source rows collide with a different canonical row for the same run/staff pair. Manual reconciliation is required.',
        v_conflicts;
    END IF;

    -- If an ID already exists, every source business field and derived amount
    -- must match. Same ID alone is not proof that the rows are equivalent.
    SELECT count(*) INTO v_conflicts
    FROM public.payroll_entries pe
    JOIN public.payroll_items pi ON pi.id = pe.id
    WHERE pi.payroll_run_id IS DISTINCT FROM pe.payroll_run_id
       OR pi.staff_id IS DISTINCT FROM pe.staff_id
       OR pi.basic_salary IS DISTINCT FROM pe.basic_salary
       OR pi.allowances IS DISTINCT FROM pe.allowances
       OR pi.bonuses IS DISTINCT FROM pe.bonuses
       OR pi.pension IS DISTINCT FROM pe.pension
       OR pi.paye IS DISTINCT FROM pe.paye
       OR pi.nhf IS DISTINCT FROM pe.nhf
       OR pi.nsitf IS DISTINCT FROM pe.nsitf
       OR pi.other_deductions IS DISTINCT FROM pe.other_deductions
       OR pi.status IS DISTINCT FROM COALESCE(pe.status, 'pending')
       OR pi.created_at IS DISTINCT FROM pe.created_at;
    IF v_conflicts > 0 THEN
      RAISE EXCEPTION
        'Payroll reconciliation stopped: % source rows share an ID with non-equivalent canonical rows.',
        v_conflicts;
    END IF;
  END IF;

  -- Preserve the original lifecycle semantics and make invalid states fail.
  ALTER TABLE public.payroll_items
    ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'pending';
  ALTER TABLE public.payroll_items
    ALTER COLUMN status SET DEFAULT 'pending';
  ALTER TABLE public.payroll_items
    ALTER COLUMN status SET NOT NULL;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.payroll_items'::regclass
      AND conname = 'payroll_items_status_check'
  ) THEN
    ALTER TABLE public.payroll_items
      ADD CONSTRAINT payroll_items_status_check
      CHECK (status IN ('pending', 'approved', 'paid'));
  END IF;

  -- Existing non-generated totals are only replaced when they agree with the
  -- server formula. A discrepancy stops the migration before those values
  -- can be overwritten.
  SELECT is_generated INTO v_generation
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'payroll_items'
    AND column_name = 'gross_salary';

  IF v_generation IS NULL THEN
    ALTER TABLE public.payroll_items
      ADD COLUMN gross_salary numeric(15,2) GENERATED ALWAYS AS
        (basic_salary + COALESCE(allowances,0) + COALESCE(overtime,0) + COALESCE(bonuses,0)) STORED;
  ELSIF v_generation <> 'ALWAYS' THEN
    EXECUTE $q$
      SELECT EXISTS (
        SELECT 1 FROM public.payroll_items
        WHERE gross_salary IS NOT NULL
          AND gross_salary IS DISTINCT FROM
            (basic_salary + COALESCE(allowances,0) + COALESCE(overtime,0) + COALESCE(bonuses,0))
      )
    $q$ INTO v_bad;
    IF v_bad THEN
      RAISE EXCEPTION 'Payroll reconciliation stopped: existing gross_salary values disagree with the server formula.';
    END IF;
    ALTER TABLE public.payroll_items DROP COLUMN gross_salary;
    ALTER TABLE public.payroll_items
      ADD COLUMN gross_salary numeric(15,2) GENERATED ALWAYS AS
        (basic_salary + COALESCE(allowances,0) + COALESCE(overtime,0) + COALESCE(bonuses,0)) STORED;
  END IF;

  SELECT is_generated INTO v_generation
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'payroll_items'
    AND column_name = 'total_deductions';

  IF v_generation IS NULL THEN
    ALTER TABLE public.payroll_items
      ADD COLUMN total_deductions numeric(15,2) GENERATED ALWAYS AS
        (COALESCE(pension,0) + COALESCE(paye,0) + COALESCE(nhf,0) + COALESCE(nsitf,0) + COALESCE(other_deductions,0)) STORED;
  ELSIF v_generation <> 'ALWAYS' THEN
    EXECUTE $q$
      SELECT EXISTS (
        SELECT 1 FROM public.payroll_items
        WHERE total_deductions IS NOT NULL
          AND total_deductions IS DISTINCT FROM
            (COALESCE(pension,0) + COALESCE(paye,0) + COALESCE(nhf,0) + COALESCE(nsitf,0) + COALESCE(other_deductions,0))
      )
    $q$ INTO v_bad;
    IF v_bad THEN
      RAISE EXCEPTION 'Payroll reconciliation stopped: existing total_deductions values disagree with the server formula.';
    END IF;
    ALTER TABLE public.payroll_items DROP COLUMN total_deductions;
    ALTER TABLE public.payroll_items
      ADD COLUMN total_deductions numeric(15,2) GENERATED ALWAYS AS
        (COALESCE(pension,0) + COALESCE(paye,0) + COALESCE(nhf,0) + COALESCE(nsitf,0) + COALESCE(other_deductions,0)) STORED;
  END IF;

  SELECT is_generated INTO v_generation
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'payroll_items'
    AND column_name = 'net_salary';

  IF v_generation IS NULL THEN
    ALTER TABLE public.payroll_items
      ADD COLUMN net_salary numeric(15,2) GENERATED ALWAYS AS
        ((basic_salary + COALESCE(allowances,0) + COALESCE(overtime,0) + COALESCE(bonuses,0))
         - (COALESCE(pension,0) + COALESCE(paye,0) + COALESCE(nhf,0) + COALESCE(nsitf,0) + COALESCE(other_deductions,0))) STORED;
  ELSIF v_generation <> 'ALWAYS' THEN
    EXECUTE $q$
      SELECT EXISTS (
        SELECT 1 FROM public.payroll_items
        WHERE net_salary IS NOT NULL
          AND net_salary IS DISTINCT FROM
            ((basic_salary + COALESCE(allowances,0) + COALESCE(overtime,0) + COALESCE(bonuses,0))
             - (COALESCE(pension,0) + COALESCE(paye,0) + COALESCE(nhf,0) + COALESCE(nsitf,0) + COALESCE(other_deductions,0)))
      )
    $q$ INTO v_bad;
    IF v_bad THEN
      RAISE EXCEPTION 'Payroll reconciliation stopped: existing net_salary values disagree with the server formula.';
    END IF;
    ALTER TABLE public.payroll_items DROP COLUMN net_salary;
    ALTER TABLE public.payroll_items
      ADD COLUMN net_salary numeric(15,2) GENERATED ALWAYS AS
        ((basic_salary + COALESCE(allowances,0) + COALESCE(overtime,0) + COALESCE(bonuses,0))
         - (COALESCE(pension,0) + COALESCE(paye,0) + COALESCE(nhf,0) + COALESCE(nsitf,0) + COALESCE(other_deductions,0))) STORED;
  END IF;

  -- Add the natural-key guard only after proving the current canonical table
  -- has no duplicates. Never drop/recreate an existing constraint.
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.payroll_items'::regclass
      AND conname = 'payroll_items_run_staff_uniq'
  ) THEN
    ALTER TABLE public.payroll_items
      ADD CONSTRAINT payroll_items_run_staff_uniq UNIQUE (payroll_run_id, staff_id);
  END IF;

  IF v_source_exists THEN
    -- Copy only genuinely new rows. Conflicting natural keys and same-ID
    -- mismatches were rejected above; no ON CONFLICT clause can hide loss.
    INSERT INTO public.payroll_items
      (id, payroll_run_id, staff_id, basic_salary, allowances, overtime, bonuses,
       pension, paye, nhf, nsitf, other_deductions,
       bank_name, account_number, status, created_at)
    SELECT
      pe.id, pe.payroll_run_id, pe.staff_id, pe.basic_salary,
      pe.allowances, 0, pe.bonuses,
      pe.pension, pe.paye, pe.nhf, pe.nsitf, pe.other_deductions,
      NULL, NULL, COALESCE(pe.status, 'pending'), pe.created_at
    FROM public.payroll_entries pe
    WHERE NOT EXISTS (
      SELECT 1 FROM public.payroll_items pi WHERE pi.id = pe.id
    );

    -- Reconcile row count, every stored source field, and the derived totals
    -- before retaining the source as an inaccessible archive.
    SELECT count(*) INTO v_mismatches
    FROM public.payroll_entries pe
    LEFT JOIN public.payroll_items pi ON pi.id = pe.id
    WHERE pi.id IS NULL
       OR pi.payroll_run_id IS DISTINCT FROM pe.payroll_run_id
       OR pi.staff_id IS DISTINCT FROM pe.staff_id
       OR pi.basic_salary IS DISTINCT FROM pe.basic_salary
       OR pi.allowances IS DISTINCT FROM pe.allowances
       OR pi.bonuses IS DISTINCT FROM pe.bonuses
       OR pi.pension IS DISTINCT FROM pe.pension
       OR pi.paye IS DISTINCT FROM pe.paye
       OR pi.nhf IS DISTINCT FROM pe.nhf
       OR pi.nsitf IS DISTINCT FROM pe.nsitf
       OR pi.other_deductions IS DISTINCT FROM pe.other_deductions
       OR pi.status IS DISTINCT FROM COALESCE(pe.status, 'pending')
       OR pi.created_at IS DISTINCT FROM pe.created_at
       OR pi.gross_salary IS DISTINCT FROM pe.gross_salary
       OR pi.total_deductions IS DISTINCT FROM pe.total_deductions
       OR pi.net_salary IS DISTINCT FROM pe.net_salary;

    IF v_mismatches > 0 THEN
      RAISE EXCEPTION
        'Payroll reconciliation stopped after copy: % source rows do not exactly match canonical rows. The transaction has been rolled back and payroll_entries remains intact.',
        v_mismatches;
    END IF;

    -- Snapshot every source column, including the source's generated totals,
    -- into a plain immutable-value archive. CTAS is intentional: the archive
    -- retains the exact stored values rather than re-evaluating old generated
    -- expressions after the canonical formula changes.
    EXECUTE 'CREATE TABLE public.payroll_entries_legacy_archive AS
             SELECT * FROM public.payroll_entries WITH NO DATA';
    EXECUTE 'INSERT INTO public.payroll_entries_legacy_archive
             SELECT * FROM public.payroll_entries';

    EXECUTE $verify$
      SELECT EXISTS (
        (SELECT * FROM public.payroll_entries
         EXCEPT ALL
         SELECT * FROM public.payroll_entries_legacy_archive)
        UNION ALL
        (SELECT * FROM public.payroll_entries_legacy_archive
         EXCEPT ALL
         SELECT * FROM public.payroll_entries)
      )
    $verify$ INTO v_bad;
    IF v_bad THEN
      RAISE EXCEPTION
        'Payroll reconciliation stopped: archive snapshot differs from payroll_entries. The transaction has been rolled back.';
    END IF;

    -- Drop the source only after the canonical copy and archive are verified.
    -- No CASCADE: dependent objects abort the transaction instead of vanishing.
    DROP TABLE public.payroll_entries;

    -- The archive has no application use. No policies + forced RLS + revoked
    -- grants make it inaccessible to anon, authenticated and service_role.
    ALTER TABLE public.payroll_entries_legacy_archive ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.payroll_entries_legacy_archive FORCE ROW LEVEL SECURITY;
    REVOKE ALL ON TABLE public.payroll_entries_legacy_archive
      FROM PUBLIC, anon, authenticated, service_role;
    COMMENT ON TABLE public.payroll_entries_legacy_archive IS
      'Read/write restricted preservation archive created by payroll reconciliation. Do not drop until independent payroll data reconciliation and retention approval.';
  END IF;
END
$payroll_reconciliation$;

COMMENT ON COLUMN public.payroll_items.gross_salary IS
  'Server-derived: basic + allowances + overtime + bonuses. GENERATED ALWAYS.';
COMMENT ON COLUMN public.payroll_items.total_deductions IS
  'Server-derived: sum of all deduction columns. GENERATED ALWAYS.';
COMMENT ON COLUMN public.payroll_items.net_salary IS
  'Server-derived: gross - total_deductions. GENERATED ALWAYS.';
COMMENT ON TABLE public.payroll_items IS
  'Canonical payroll line-item table. Legacy payroll_entries rows are copied only after conflict checks and retained in payroll_entries_legacy_archive for independent reconciliation.';
