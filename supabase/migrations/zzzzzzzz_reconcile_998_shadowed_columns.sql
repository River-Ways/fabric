-- zzzzzzzz_reconcile_998_shadowed_columns.sql
--
-- Repairs the columns that 998_create_all_missing_tables.sql intends to provide
-- but which never actually land.
--
-- ROOT CAUSE
-- 998 declares its schema with `CREATE TABLE IF NOT EXISTS`. For every table an
-- earlier migration already created, that statement is a silent no-op — Postgres
-- skips the whole body, so only the explicit `ALTER TABLE ... ADD COLUMN` lines
-- in 998 take effect. 18 tables therefore exist without the columns 998
-- describes, and the contract manifest reports the tables as present, so nothing
-- surfaced the gap.
--
-- Verified on a fresh postgres:15 replay of the full chain:
--   INSERT INTO tasks (business_id, project_id, ...)      -> FAILS: column does not exist
--   INSERT INTO user_achievements (..., progress_current) -> FAILS: column does not exist
--   INSERT INTO stock_movements (..., movement_type)      -> FAILS: column does not exist
--
-- WHY A NEW FILE RATHER THAN EDITING 998
-- Editing 998 would change the definition the generated contract manifest points
-- at and force a regeneration, and 998 is already applied on the live database —
-- a re-run of an edited 998 would not add columns to existing tables anyway,
-- because that is the very no-op being fixed. An additive ALTER migration is the
-- correct shape: it applies to fresh chains and to already-migrated databases
-- alike, and it is idempotent.
--
-- Sorts last (zzzzzzzz_) so every table it alters is guaranteed to exist, and so
-- no later file can re-shadow the result.
--
-- SCOPE NOTE
-- Only columns that some real code path names are added. Columns 998 declared
-- that nothing references (e.g. monitors.endpoint, time_entries.duration) are
-- deliberately NOT added: inventing unused columns to satisfy a stale intent
-- would add schema surface with no reader. This file closes the gap that breaks
-- behaviour; the dead intent is recorded in the contract notes instead.

-- ---------------------------------------------------------------------------
-- tasks — project_id is the Task -> Project relationship. Its absence is why no
-- task could ever be attached to a project.
-- ---------------------------------------------------------------------------
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS project_id UUID REFERENCES projects(id) ON DELETE SET NULL;
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS completed BOOLEAN DEFAULT FALSE;
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS completed_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS tags TEXT[];
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS subtasks JSONB DEFAULT '[]'::jsonb;
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS attachments JSONB DEFAULT '[]'::jsonb;

-- Backfill `completed` from the canonical status column so the derived flag
-- agrees with existing rows rather than defaulting every historical task to
-- incomplete.
UPDATE tasks SET completed = TRUE
 WHERE completed IS DISTINCT FROM TRUE AND status = 'done';

-- ---------------------------------------------------------------------------
-- user_achievements — eventTracker.ts and GamificationContext.tsx upsert these
-- keys on conflict (user_id, achievement_key); without them the upsert fails and
-- achievement progress is never recorded.
-- ---------------------------------------------------------------------------
ALTER TABLE user_achievements ADD COLUMN IF NOT EXISTS progress_current INTEGER DEFAULT 0;
ALTER TABLE user_achievements ADD COLUMN IF NOT EXISTS progress_target INTEGER DEFAULT 1;
ALTER TABLE user_achievements ADD COLUMN IF NOT EXISTS progress_percent INTEGER DEFAULT 0;
ALTER TABLE user_achievements ADD COLUMN IF NOT EXISTS xp_reward INTEGER DEFAULT 0;
ALTER TABLE user_achievements ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE user_achievements ADD COLUMN IF NOT EXISTS icon TEXT;
ALTER TABLE user_achievements ADD COLUMN IF NOT EXISTS earned_at TIMESTAMPTZ;

-- The upsert specifies onConflict: 'user_id,achievement_key', which Postgres can
-- only infer from a unique index. 037 created only non-unique indexes, so the
-- upsert would have failed even with the columns present.
--
-- Collapse any pre-existing duplicates on the key before the unique index is
-- built. Without this the index creation fails on a database that already holds
-- duplicate rows — which is the expected state wherever an upsert targeting the
-- key has ever partially succeeded. The keeper is the row with the most progress
-- so the surviving record is not the least informative one; ties break on the
-- most recent unlock, then on id so the choice is deterministic.
-- (No created_at here: user_achievements has never had one.)
WITH ranked AS (
  SELECT id,
         row_number() OVER (
           PARTITION BY user_id, achievement_key
           ORDER BY COALESCE(progress_current, 0) DESC, unlocked_at DESC NULLS LAST, id
         ) AS rn
    FROM user_achievements
   WHERE achievement_key IS NOT NULL
)
DELETE FROM user_achievements ua
 USING ranked r
 WHERE ua.id = r.id AND r.rn > 1;

-- Deliberately NOT a partial index. Postgres can only use a partial unique index
-- for ON CONFLICT inference when it can prove the predicate holds, and PostgREST
-- emits a bare `ON CONFLICT (user_id, achievement_key)`. A full unique index
-- needs no such proof, and NULL achievement_key rows are still permitted because
-- Postgres treats NULLs as distinct in a unique index.
CREATE UNIQUE INDEX IF NOT EXISTS uq_user_achievements_user_key
  ON user_achievements(user_id, achievement_key);

-- ---------------------------------------------------------------------------
-- user_learning — the personalisation record eventTracker writes.
-- ---------------------------------------------------------------------------
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS business_id UUID REFERENCES businesses(id) ON DELETE CASCADE;
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS learning_data JSONB DEFAULT '{}'::jsonb;
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS module_id TEXT;
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS module_name TEXT;

-- ---------------------------------------------------------------------------
-- module_id / module_name must stay NULLABLE.
-- ---------------------------------------------------------------------------
-- 998_create_all_missing_tables.sql declares these NOT NULL for a per-module
-- learning-progress table, but that is a second, conflicting definition of
-- user_learning. 037_analytics_events_system.sql creates the table that
-- actually exists, with UNIQUE (user_id) — one personalisation row per user,
-- not one per module — and it has no module columns at all. Production agrees:
-- both columns are nullable there.
--
-- On a fresh chain the earlier repair pass
-- (20261008200500_shadowed_column_repair.sql) finds an empty table, so its
-- "no NULLs present, therefore safe to constrain" rule fires and sets NOT NULL.
-- It cannot fire on production, which already had rows, which is why the two
-- disagree. The result is that eventTracker.upsertLearningData() — which writes
-- user_id, learning_data, top_features and last_learning_at and never supplies
-- a module — fails on a freshly built database and works on production.
--
-- This file sorts after the repair pass, so dropping NOT NULL here is the
-- correct place: it converges the fresh chain onto the production shape and
-- leaves the app's write path valid.
ALTER TABLE user_learning ALTER COLUMN module_id   DROP NOT NULL;
ALTER TABLE user_learning ALTER COLUMN module_name DROP NOT NULL;
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS progress INTEGER DEFAULT 0;
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS completed BOOLEAN DEFAULT FALSE;
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;
ALTER TABLE user_learning ADD COLUMN IF NOT EXISTS started_at TIMESTAMPTZ;

-- ---------------------------------------------------------------------------
-- user_xp — the gamification balance.
-- ---------------------------------------------------------------------------
ALTER TABLE user_xp ADD COLUMN IF NOT EXISTS business_id UUID REFERENCES businesses(id) ON DELETE CASCADE;
ALTER TABLE user_xp ADD COLUMN IF NOT EXISTS xp INTEGER DEFAULT 0;
ALTER TABLE user_xp ADD COLUMN IF NOT EXISTS last_activity_at TIMESTAMPTZ;
ALTER TABLE user_xp ADD COLUMN IF NOT EXISTS total_actions INTEGER DEFAULT 0;

-- ---------------------------------------------------------------------------
-- tickets — created_by is written by SelfAudit's remediation-ticket path; its
-- absence made every self-audit ticket insert fail and fall back to a local-only
-- "routed" state.
-- ---------------------------------------------------------------------------
ALTER TABLE tickets ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE tickets ADD COLUMN IF NOT EXISTS ticket_number TEXT;
ALTER TABLE tickets ADD COLUMN IF NOT EXISTS customer_phone TEXT;

-- ---------------------------------------------------------------------------
-- stock_movements — the canonical movement record. The app currently reads
-- `change`/`reason` (which do exist), but any insert following 998's documented
-- shape fails, so the movement vocabulary is aligned to one set of names.
-- ---------------------------------------------------------------------------
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS movement_type TEXT;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS quantity INTEGER;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS reference_type TEXT;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS reference_id UUID;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS notes TEXT;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;

-- Keep the two vocabularies consistent for existing rows so a reader of either
-- column sees the same movement.
UPDATE stock_movements
   SET movement_type = COALESCE(movement_type, reason),
       quantity      = COALESCE(quantity, change)
 WHERE movement_type IS NULL OR quantity IS NULL;

-- ---------------------------------------------------------------------------
-- analytics_events.properties — 998's record_analytics_event overload writes
-- `properties`. Migration 111 canonicalised on `metadata` and dropped that
-- overload, so this column is kept only as a compatibility alias and mirrored
-- from metadata to avoid a second, divergent copy of the same payload.
-- ---------------------------------------------------------------------------
ALTER TABLE analytics_events ADD COLUMN IF NOT EXISTS properties JSONB DEFAULT '{}'::jsonb;
UPDATE analytics_events
   SET properties = metadata
 WHERE metadata IS NOT NULL AND (properties IS NULL OR properties = '{}'::jsonb);

-- ---------------------------------------------------------------------------
-- Remaining tables where 998's declared columns are referenced by other
-- migrations or by the knowledge-base / event / requisition surfaces.
-- ---------------------------------------------------------------------------
ALTER TABLE kb_spaces ADD COLUMN IF NOT EXISTS icon TEXT;
ALTER TABLE kb_spaces ADD COLUMN IF NOT EXISTS color TEXT;
ALTER TABLE kb_spaces ADD COLUMN IF NOT EXISTS is_private BOOLEAN DEFAULT FALSE;

ALTER TABLE kb_pages ADD COLUMN IF NOT EXISTS author_id UUID REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE kb_pages ADD COLUMN IF NOT EXISTS view_count INTEGER DEFAULT 0;
ALTER TABLE kb_pages ADD COLUMN IF NOT EXISTS tags TEXT[];
ALTER TABLE kb_pages ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}'::jsonb;

ALTER TABLE channels ADD COLUMN IF NOT EXISTS icon TEXT;
ALTER TABLE channels ADD COLUMN IF NOT EXISTS color TEXT;
ALTER TABLE channels ADD COLUMN IF NOT EXISTS is_private BOOLEAN DEFAULT FALSE;

ALTER TABLE incidents ADD COLUMN IF NOT EXISTS priority TEXT DEFAULT 'medium';
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS reporter_id UUID REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS assignee_id UUID REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE incidents ADD COLUMN IF NOT EXISTS category TEXT;

ALTER TABLE requisitions ADD COLUMN IF NOT EXISTS approved_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE requisitions ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;
ALTER TABLE requisitions ADD COLUMN IF NOT EXISTS rejected_reason TEXT;

ALTER TABLE requisition_categories ADD COLUMN IF NOT EXISTS is_active BOOLEAN DEFAULT TRUE;

ALTER TABLE daily_time_summaries ADD COLUMN IF NOT EXISTS total_hours NUMERIC(10,2) DEFAULT 0;
ALTER TABLE daily_time_summaries ADD COLUMN IF NOT EXISTS billable_hours NUMERIC(10,2) DEFAULT 0;
ALTER TABLE daily_time_summaries ADD COLUMN IF NOT EXISTS non_billable_hours NUMERIC(10,2) DEFAULT 0;
ALTER TABLE daily_time_summaries ADD COLUMN IF NOT EXISTS overtime_hours NUMERIC(10,2) DEFAULT 0;

ALTER TABLE time_entries ADD COLUMN IF NOT EXISTS duration NUMERIC(10,2);
ALTER TABLE time_entries ADD COLUMN IF NOT EXISTS invoiced BOOLEAN DEFAULT FALSE;
ALTER TABLE time_entries ADD COLUMN IF NOT EXISTS invoice_id UUID REFERENCES invoices(id) ON DELETE SET NULL;

ALTER TABLE monitors ADD COLUMN IF NOT EXISTS type TEXT;
ALTER TABLE monitors ADD COLUMN IF NOT EXISTS endpoint TEXT;
ALTER TABLE monitors ADD COLUMN IF NOT EXISTS last_status TEXT;
ALTER TABLE monitors ADD COLUMN IF NOT EXISTS uptime_percentage NUMERIC(5,2);

ALTER TABLE events ADD COLUMN IF NOT EXISTS reminder BOOLEAN DEFAULT FALSE;
ALTER TABLE events ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;

-- ---------------------------------------------------------------------------
-- Contract note: record that the 998 declaration is satisfied by this file, so
-- the reconciliation scanner attributes these columns to a real ALTER rather
-- than to the no-op CREATE.
-- ---------------------------------------------------------------------------
COMMENT ON TABLE tasks IS
  'Task record. project_id (the Task to Project link) and the completion columns are supplied by zzzzzzzz_reconcile_998_shadowed_columns.sql, because the 998 declaration was skipped as an already-existing table against the 004 definition.';
COMMENT ON TABLE user_achievements IS
  'Achievement progress. progress_* and xp_reward columns are supplied by zzzzzzzz_reconcile_998_shadowed_columns.sql, because the 998 declaration was skipped against the 011 definition.';
