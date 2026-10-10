-- documents: a generic attachment edge (Huly depth benchmark, Gap 2 — P1).
--
-- FOUND BY: docs/architecture/HULY_DEEP_SOURCE_BENCHMARK_2026-10-09.md. Huly's
-- `TAttachedDoc` lets ANY object own attachments through one shape
-- (`attachedTo` / `attachedToClass` / `collection`). Avenize has that generic
-- shape for comments (`comments.entity_type` + `entity_id`, 038) but NOT for
-- documents. Modules worked around it four times over: `staff_documents`,
-- `ticket_attachments`, `file_attachments`, `capture_attachments`.
--
-- WHY IT MATTERS (§7 / §16 of the directive)
-- The benchmark's own question is whether CRM, Projects, Finance and HR behave
-- as ONE connected system or as separate applications under one shell. A
-- document that cannot point at the deal, project, invoice or employee it
-- belongs to is exactly that separation — and §16 says an Attachment/Document
-- primitive should not be represented by ad-hoc tables in unrelated modules.
-- It also completes the graph surface shipped alongside this: `connected_records`
-- can now traverse documents like any other record.
--
-- SCOPE. Deliberately additive and narrow:
--   * two nullable columns + an index (no backfill, no rewrite of `documents`)
--   * one membership-guarded RPC to set the edge, verifying BOTH rows share the
--     caller's business
--   * the four workaround tables are NOT modified here — migrating their data is
--     a separate reviewed change with its own backfill and rollback story.
-- Existing rows keep working: the columns are NULL and nothing reads them yet.

-- ============================================================
-- 1. The generic edge.
-- ============================================================
ALTER TABLE public.documents ADD COLUMN IF NOT EXISTS entity_type TEXT;
ALTER TABLE public.documents ADD COLUMN IF NOT EXISTS entity_id UUID;

COMMENT ON COLUMN public.documents.entity_type IS
'Canonical type of the record this document is attached to (deal, project, invoice, employee, ...). NULL = a free-standing document.';
COMMENT ON COLUMN public.documents.entity_id IS
'The record this document belongs to. Interpretation depends on entity_type.';

CREATE INDEX IF NOT EXISTS idx_documents_entity
  ON public.documents(business_id, entity_type, entity_id)
  WHERE entity_type IS NOT NULL AND entity_id IS NOT NULL;

-- Enforce same-tenant targets even when a caller bypasses link_document and
-- writes the nullable attachment columns directly through an allowed UPDATE.
CREATE OR REPLACE FUNCTION public.validate_document_entity_link()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $
DECLARE
  v_entity_type TEXT;
  v_target_exists BOOLEAN := FALSE;
BEGIN
  IF NEW.entity_type IS NULL AND NEW.entity_id IS NULL THEN
    RETURN NEW;
  END IF;
  IF NEW.entity_type IS NULL OR btrim(NEW.entity_type) = '' OR NEW.entity_id IS NULL THEN
    RAISE EXCEPTION 'entity_type and entity_id must both be set'
      USING ERRCODE = '22004';
  END IF;

  v_entity_type := CASE lower(btrim(NEW.entity_type))
    WHEN 'contact' THEN 'customer'
    WHEN 'person' THEN 'customer'
    WHEN 'company' THEN 'customer'
    WHEN 'organization' THEN 'customer'
    WHEN 'employee' THEN 'staff'
    ELSE lower(btrim(NEW.entity_type))
  END;

  v_target_exists := CASE v_entity_type
    WHEN 'customer' THEN EXISTS (SELECT 1 FROM public.contacts x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id)
    WHEN 'deal' THEN EXISTS (SELECT 1 FROM public.deals x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id)
    WHEN 'invoice' THEN EXISTS (SELECT 1 FROM public.invoices x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id)
    WHEN 'payment' THEN EXISTS (SELECT 1 FROM public.payments x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id)
    WHEN 'staff' THEN EXISTS (SELECT 1 FROM public.staff x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id)
    WHEN 'task' THEN EXISTS (SELECT 1 FROM public.tasks x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id)
    WHEN 'project' THEN EXISTS (SELECT 1 FROM public.projects x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id)
    WHEN 'document' THEN EXISTS (SELECT 1 FROM public.documents x WHERE x.id = NEW.entity_id AND x.business_id = NEW.business_id AND x.id <> NEW.id)
    ELSE FALSE
  END;

  IF NOT v_target_exists THEN
    RAISE EXCEPTION 'target record not found in document business or unsupported entity type'
      USING ERRCODE = '42501';
  END IF;

  NEW.entity_type := v_entity_type;
  RETURN NEW;
END;
$;

DROP TRIGGER IF EXISTS validate_document_entity_link ON public.documents;
CREATE TRIGGER validate_document_entity_link
  BEFORE INSERT OR UPDATE OF entity_type, entity_id, business_id ON public.documents
  FOR EACH ROW EXECUTE FUNCTION public.validate_document_entity_link();

-- Keep the relationship graph transactionally consistent for RPC calls AND
-- direct authorized table writes. Updating/detaching a document removes the
-- previous edge; setting a valid target creates the canonical entity -> document
-- edge; deleting a document removes all graph edges that reference it.
CREATE OR REPLACE FUNCTION public.sync_document_entity_link()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM public.entity_relationships
     WHERE business_id = OLD.business_id
       AND ((target_type = 'document' AND target_id = OLD.id)
         OR (source_type = 'document' AND source_id = OLD.id));
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF (OLD.business_id, OLD.entity_type, OLD.entity_id)
       IS DISTINCT FROM
       (NEW.business_id, NEW.entity_type, NEW.entity_id) THEN
      IF OLD.entity_type IS NOT NULL AND OLD.entity_id IS NOT NULL THEN
        DELETE FROM public.entity_relationships
         WHERE business_id = OLD.business_id
           AND source_type = OLD.entity_type
           AND source_id = OLD.entity_id
           AND relationship = 'has_document'
           AND target_type = 'document'
           AND target_id = OLD.id;
      END IF;

      IF NEW.entity_type IS NOT NULL AND NEW.entity_id IS NOT NULL THEN
        PERFORM public.link_entities(
          NEW.business_id, NEW.entity_type, NEW.entity_id, 'has_document',
          'document', NEW.id, 'explicit');
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' AND NEW.entity_type IS NOT NULL AND NEW.entity_id IS NOT NULL THEN
    PERFORM public.link_entities(
      NEW.business_id, NEW.entity_type, NEW.entity_id, 'has_document',
      'document', NEW.id, 'explicit');
  END IF;
  RETURN NEW;
END;
$;

DROP TRIGGER IF EXISTS sync_document_entity_link ON public.documents;
CREATE TRIGGER sync_document_entity_link
  AFTER INSERT OR UPDATE OR DELETE ON public.documents
  FOR EACH ROW EXECUTE FUNCTION public.sync_document_entity_link();

REVOKE ALL ON FUNCTION public.sync_document_entity_link() FROM PUBLIC;
DO $
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.sync_document_entity_link() FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.sync_document_entity_link() FROM authenticated';
  END IF;
END $;

REVOKE ALL ON FUNCTION public.validate_document_entity_link() FROM PUBLIC;
DO $
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.validate_document_entity_link() FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.validate_document_entity_link() FROM authenticated';
  END IF;
END $;

-- ============================================================
-- 2. link_document: the only writer of the edge.
-- ============================================================
CREATE OR REPLACE FUNCTION public.link_document(
  p_document_id UUID,
  p_entity_type TEXT,
  p_entity_id UUID
) RETURNS VOID AS $$
DECLARE
  v_business UUID;
  v_entity_type TEXT;
  v_target_exists BOOLEAN := FALSE;
BEGIN
  IF p_entity_type IS NULL OR btrim(p_entity_type) = '' THEN
    RAISE EXCEPTION 'entity_type is required' USING ERRCODE = '22004';
  END IF;
  IF p_entity_id IS NULL THEN
    RAISE EXCEPTION 'entity_id is required' USING ERRCODE = '22004';
  END IF;

  SELECT cs.business_id INTO v_business
  FROM public.get_current_staff() cs
  LIMIT 1;

  IF v_business IS NULL THEN
    RAISE EXCEPTION 'no business membership for caller' USING ERRCODE = '42501';
  END IF;

  -- The document must belong to the caller's business. The RLS UPDATE policy
  -- already scopes the row, but this makes the failure explicit rather than a
  -- silent zero-row update.
  IF NOT EXISTS (
    SELECT 1 FROM public.documents d
    WHERE d.id = p_document_id AND d.business_id = v_business
  ) THEN
    RAISE EXCEPTION 'document not found in caller business' USING ERRCODE = '42501';
  END IF;

  -- Normalize UI aliases to the graph's canonical labels, then prove the
  -- target exists in the SAME tenant before storing either the typed edge or
  -- the generic graph edge. link_entities only guards membership in the
  -- business_id; it does not validate endpoint ownership for internal callers.
  v_entity_type := CASE lower(btrim(p_entity_type))
    WHEN 'contact' THEN 'customer'
    WHEN 'person' THEN 'customer'
    WHEN 'company' THEN 'customer'
    WHEN 'organization' THEN 'customer'
    WHEN 'employee' THEN 'staff'
    ELSE lower(btrim(p_entity_type))
  END;

  v_target_exists := CASE v_entity_type
    WHEN 'customer' THEN EXISTS (SELECT 1 FROM public.contacts x WHERE x.id = p_entity_id AND x.business_id = v_business)
    WHEN 'deal' THEN EXISTS (SELECT 1 FROM public.deals x WHERE x.id = p_entity_id AND x.business_id = v_business)
    WHEN 'invoice' THEN EXISTS (SELECT 1 FROM public.invoices x WHERE x.id = p_entity_id AND x.business_id = v_business)
    WHEN 'payment' THEN EXISTS (SELECT 1 FROM public.payments x WHERE x.id = p_entity_id AND x.business_id = v_business)
    WHEN 'staff' THEN EXISTS (SELECT 1 FROM public.staff x WHERE x.id = p_entity_id AND x.business_id = v_business)
    WHEN 'task' THEN EXISTS (SELECT 1 FROM public.tasks x WHERE x.id = p_entity_id AND x.business_id = v_business)
    WHEN 'project' THEN EXISTS (SELECT 1 FROM public.projects x WHERE x.id = p_entity_id AND x.business_id = v_business)
    WHEN 'document' THEN EXISTS (SELECT 1 FROM public.documents x WHERE x.id = p_entity_id AND x.business_id = v_business AND x.id <> p_document_id)
    ELSE FALSE
  END;

  IF NOT v_target_exists THEN
    RAISE EXCEPTION 'target record not found in caller business or unsupported entity type'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.documents
  SET entity_type = v_entity_type,
      entity_id = p_entity_id,
      updated_at = NOW()
  WHERE id = p_document_id AND business_id = v_business;

  -- The AFTER trigger synchronizes the graph edge in the same transaction.
  -- That keeps direct authorized writes and RPC writes consistent and ensures
  -- detach/relink operations cannot leave stale relationship edges.
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

COMMENT ON FUNCTION public.link_document(UUID, TEXT, UUID) IS
'Attach a document to a business record (deal, project, invoice, employee, ...). Membership-guarded: the document must belong to the caller''s business.';

-- unlink_document: detach without deleting the file.
CREATE OR REPLACE FUNCTION public.unlink_document(p_document_id UUID)
RETURNS VOID AS $$
DECLARE
  v_business UUID;
BEGIN
  SELECT cs.business_id INTO v_business
  FROM public.get_current_staff() cs
  LIMIT 1;

  IF v_business IS NULL THEN
    RAISE EXCEPTION 'no business membership for caller' USING ERRCODE = '42501';
  END IF;

  UPDATE public.documents
  SET entity_type = NULL, entity_id = NULL, updated_at = NOW()
  WHERE id = p_document_id AND business_id = v_business;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ============================================================
-- 3. Least privilege. The role is checked first: on a bare Postgres (CI's
--    migration-test image) `authenticated` does not exist and an unguarded
--    GRANT aborts the file even though the functions were created.
-- ============================================================
DO $$
BEGIN
  EXECUTE 'REVOKE EXECUTE ON FUNCTION public.link_document(UUID,TEXT,UUID) FROM PUBLIC';
EXCEPTION WHEN undefined_function THEN NULL; WHEN undefined_object THEN NULL;
END $$;

DO $$
BEGIN
  EXECUTE 'REVOKE EXECUTE ON FUNCTION public.unlink_document(UUID) FROM PUBLIC';
EXCEPTION WHEN undefined_function THEN NULL; WHEN undefined_object THEN NULL;
END $$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.link_document(UUID,TEXT,UUID) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.unlink_document(UUID) TO authenticated';
  END IF;
EXCEPTION WHEN undefined_function THEN NULL;
END $$;
