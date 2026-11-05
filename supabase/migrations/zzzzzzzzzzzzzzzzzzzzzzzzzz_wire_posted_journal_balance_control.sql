-- ============================================================================
-- AVZ-26 — wire the posted-entry balance control that was declared but never attached
-- ============================================================================
-- DEFECT (found by tests/database/48_financial_ledger_extended.sql, which is
-- what a permanent regression suite is for):
--
--   20260909115925_operational_hardening_20260909120000.sql declares
--   assert_posted_journal_entry_balanced() and then runs
--
--       drop trigger if exists trg_assert_posted_journal_entry_balanced
--         on public.journal_entries;
--
--   ...but no migration anywhere CREATES that trigger. The `drop` is a no-op
--   on every application. The function is therefore dead code, and there is no
--   database-level guarantee that a journal entry marked 'posted' balances.
--
--   The guard that does exist is inside avenize_post_journal_entry (it rejects
--   unbalanced lines before inserting). That protects the one primitive, not
--   the invariant: a direct INSERT, a future primitive, or a bug in the
--   existing one can still produce an unbalanced POSTED entry, which is
--   exactly the condition a ledger must make impossible.
--
--   Client EXECUTE on the function was revoked (20260909223500), confirming it
--   was intended as an internal control. This file completes it.
--
-- WHY A CONSTRAINT TRIGGER: both posting primitives insert the journal_entries
-- header with status 'posted' and insert journal_lines afterwards. A plain
-- AFTER INSERT trigger on journal_entries would therefore fire before any line
-- exists and reject every legitimate posting. A DEFERRABLE INITIALLY DEFERRED
-- constraint trigger fires at COMMIT, after the lines are present, and still
-- runs inside the posting transaction so a violation rolls the whole posting
-- back. It is not deferrable to a later transaction.
--
-- Idempotent: dropping before creating means a replay converges on exactly one
-- trigger, which is the same technique the zz*_closure.sql files use.
-- ============================================================================

drop trigger if exists trg_assert_posted_journal_entry_balanced on public.journal_entries;

create constraint trigger trg_assert_posted_journal_entry_balanced
  after insert or update on public.journal_entries
  deferrable initially deferred
  for each row
  execute function public.assert_posted_journal_entry_balanced();

comment on trigger trg_assert_posted_journal_entry_balanced on public.journal_entries is
  'AVZ-26: a journal entry with status = posted must have balanced lines at commit. '
  'The function was declared in 20260909115925 but never attached; this wires it.';
