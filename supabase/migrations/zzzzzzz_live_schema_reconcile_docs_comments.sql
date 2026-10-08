-- Live-schema reconciliation for the document and comment surfaces.
--
-- Two-way drift, verified against the live PostgREST schema cache on
-- 2026-10-08. Neither shape is a superset of the other:
--
--   documents
--     live      : id, business_id, name, mime_type, folder_id, category,
--                 created_at, updated_at, url, type, size, is_starred
--     migration : 038_critical_infrastructure.sql defines the richer shape
--                 (file_type, size_bytes, storage_path, storage_url, version,
--                 tags, metadata, status, ...) but NOT url/type/size/is_starred
--     => DocumentsHub.tsx works on live and breaks on a migration-built DB.
--
--   document_folders
--     live      : id, business_id, name, parent_id, created_at
--     migration : 038 also defines updated_at
--
--   comments
--     live      : id, business_id, created_at  (a stub: 038's
--                 CREATE TABLE IF NOT EXISTS was a no-op against a pre-existing
--                 table, and no ALTER ever widened it)
--     migration : 038 defines the full comment model
--     => CommentsPage reads content/user_id/parent_id/reactions/... and cannot
--        work against the live shape.
--
-- This file is additive and idempotent, matching the zzzz_live_schema_reconcile
-- precedent: it makes the canonical table a SUPERSET of both shapes so the
-- frontend works on live and a fresh chain-built DB alike. Nothing is dropped
-- and no existing column is retyped.

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- documents: the columns the document UI reads and writes.
-- ---------------------------------------------------------------------------
ALTER TABLE public.documents ADD COLUMN IF NOT EXISTS url TEXT;
ALTER TABLE public.documents ADD COLUMN IF NOT EXISTS type TEXT;
ALTER TABLE public.documents ADD COLUMN IF NOT EXISTS size BIGINT;
ALTER TABLE public.documents ADD COLUMN IF NOT EXISTS is_starred BOOLEAN DEFAULT FALSE;

-- Backfill the app-facing column from the canonical storage columns so a row
-- created by the 038 shape is still reachable by the UI. Guarded on column
-- existence because a live table may predate either column.
DO $reconcile$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'documents'
      AND column_name = 'storage_path'
  ) THEN
    UPDATE public.documents
       SET url = COALESCE(url, storage_path)
     WHERE url IS NULL;
  ELSIF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'documents'
      AND column_name = 'storage_url'
  ) THEN
    UPDATE public.documents
       SET url = COALESCE(url, storage_url)
     WHERE url IS NULL;
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'documents'
      AND column_name = 'file_type'
  ) THEN
    UPDATE public.documents
       SET type = COALESCE(type, file_type)
     WHERE type IS NULL;
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'documents'
      AND column_name = 'size_bytes'
  ) THEN
    UPDATE public.documents
       SET size = COALESCE(size, size_bytes)
     WHERE size IS NULL;
  END IF;
END
$reconcile$;

-- ---------------------------------------------------------------------------
-- document_folders: updated_at is defined in 038 but absent on live.
-- ---------------------------------------------------------------------------
ALTER TABLE public.document_folders ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

-- ---------------------------------------------------------------------------
-- comments: widen the live stub to the canonical comment model.
-- ---------------------------------------------------------------------------
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS content TEXT;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS content_html TEXT;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS entity_type TEXT;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS entity_id UUID;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS parent_id UUID REFERENCES public.comments(id) ON DELETE CASCADE;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS depth INTEGER DEFAULT 0;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS mentions UUID[] DEFAULT '{}';
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS reactions JSONB DEFAULT '{}';
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS is_edited BOOLEAN DEFAULT FALSE;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN DEFAULT FALSE;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_comments_entity ON public.comments(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_comments_parent ON public.comments(parent_id);
CREATE INDEX IF NOT EXISTS idx_comments_created ON public.comments(created_at DESC);

-- The live stub predates the canonical shape, so it carries no RLS policies
-- from 038 (its CREATE TABLE IF NOT EXISTS was a no-op). Re-assert the
-- business-scoped policies idempotently; the canonical helper is
-- get_current_staff(), which is what the rest of the chain uses.
ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;

-- get_current_staff() is defined by 001, which sorts before this file in the
-- canonical chain. Guarded so the file is still valid when applied standalone
-- (a bare postgres without the chain), matching the zzzz reconcile precedent.
DO $policies$
BEGIN
  IF to_regprocedure('public.get_current_staff()') IS NULL THEN
    RAISE NOTICE 'get_current_staff() absent; skipping comments policies';
    RETURN;
  END IF;

  DROP POLICY IF EXISTS "Business staff can view comments" ON public.comments;
  CREATE POLICY "Business staff can view comments"
    ON public.comments FOR SELECT
    USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

  DROP POLICY IF EXISTS "Business staff can manage own comments" ON public.comments;
  CREATE POLICY "Business staff can manage own comments"
    ON public.comments FOR ALL
    USING (business_id IN (SELECT business_id FROM public.get_current_staff())
           AND user_id = auth.uid())
    WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()));
END
$policies$;

-- Grants: a bare postgres has no default privileges, and the live project may
-- have narrowed them. Guarded because the roles are absent on bare postgres.
DO $grants$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT SELECT, INSERT, UPDATE, DELETE ON public.comments TO authenticated;
    GRANT SELECT, INSERT, UPDATE, DELETE ON public.documents TO authenticated;
    GRANT SELECT, INSERT, UPDATE, DELETE ON public.document_folders TO authenticated;
  END IF;
END
$grants$;
