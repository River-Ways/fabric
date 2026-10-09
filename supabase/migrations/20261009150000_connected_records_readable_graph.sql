-- connected_records: the readable half of the relationship graph.
--
-- FOUND BY: a Huly depth benchmark. Huly's signature strength is that every
-- record shows what it is related to — you open a deal and see the customer,
-- the invoices it created and the person who owns it, each a click away.
-- Avenize has the same graph (entity_relationships, populated by the event bus
-- via handler_derive_relationships) and a traversal helper
-- (business_relationships / recursive_neighbors since 060/087), but that helper
-- returns only (entity_type, entity_id, depth, path). Nothing resolvable.
--
-- MEASURED: fetchRelationships had ZERO callers in src/. The graph was written
-- on every DealWon and read by nobody, so a business that genuinely is one
-- connected system still LOOKED like separate modules sharing a shell. The
-- missing piece was never the data — it was that an id alone is not usable.
--
-- WHY A NEW RPC RATHER THAN RESOLVING IN THE CLIENT
-- The neighbour type is stored as a free-text label ('customer', 'staff',
-- 'invoice', 'payment', 'deal' — the types handler_derive_relationships
-- writes). Mapping a label to a table and then to a display name would put a
-- per-type table map in the browser, which is exactly the kind of parallel
-- model this codebase avoids. business_ontology (060) already holds the
-- canonical label -> table map, so resolution belongs next to it.
--
-- SECURITY
-- Membership-guarded on p_business_id via get_current_staff(), matching
-- business_relationships. The guard RETURNs an empty set rather than raising,
-- so a client that guesses a foreign business id learns nothing. The mapped
-- title tables are read with a business_id predicate in addition to the
-- guard, so even a bad ontology row cannot cross tenants.
--
-- READ-ONLY. No new table, no new edge, no write path.

CREATE OR REPLACE FUNCTION public.connected_records(
  p_business_id UUID,
  p_start_type TEXT,
  p_start_id UUID,
  p_max_depth INTEGER DEFAULT 2
) RETURNS TABLE(
  entity_type TEXT,
  entity_id UUID,
  title TEXT,
  subtitle TEXT,
  relationship TEXT,
  depth INTEGER
) AS $$
DECLARE
  v_business UUID;
BEGIN
  -- Membership guard. Anonymous or foreign callers get an empty set.
  SELECT cs.business_id INTO v_business
  FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id
  LIMIT 1;

  IF v_business IS NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
  WITH reachable AS (
    SELECT n.entity_type, n.entity_id, n.depth
    FROM public.recursive_neighbors(p_business_id, p_start_type, p_start_id, GREATEST(1, LEAST(p_max_depth, 3))) n
    WHERE NOT (n.entity_type = p_start_type AND n.entity_id = p_start_id)
  ),
  -- The label that connects this neighbour to the starting record, so the
  -- panel can say "owns" / "for_customer" rather than just listing rows.
  edges AS (
    SELECT er.target_type, er.target_id, er.relationship
    FROM public.entity_relationships er
    WHERE er.business_id = p_business_id
      AND er.source_type = p_start_type
      AND er.source_id = p_start_id
  ),
  resolved AS (
    SELECT r.entity_type, r.entity_id, e.relationship, r.depth,
      CASE r.entity_type
        WHEN 'customer' THEN (SELECT c.name FROM public.contacts c
                              WHERE c.id = r.entity_id AND c.business_id = p_business_id)
        WHEN 'deal' THEN (SELECT d.title FROM public.deals d
                          WHERE d.id = r.entity_id AND d.business_id = p_business_id)
        WHEN 'invoice' THEN (SELECT COALESCE(i.invoice_number, i.client_name) FROM public.invoices i
                             WHERE i.id = r.entity_id AND i.business_id = p_business_id)
        WHEN 'payment' THEN (SELECT p.reference FROM public.payments p
                             WHERE p.id = r.entity_id AND p.business_id = p_business_id)
        WHEN 'staff' THEN (SELECT s.name FROM public.staff s
                           WHERE s.id = r.entity_id AND s.business_id = p_business_id)
        WHEN 'task' THEN (SELECT t.title FROM public.tasks t
                          WHERE t.id = r.entity_id AND t.business_id = p_business_id)
        WHEN 'project' THEN (SELECT pr.name FROM public.projects pr
                             WHERE pr.id = r.entity_id AND pr.business_id = p_business_id)
        -- Documents are a first-class connection: a deal links to its contract
        -- through the generic attachment edge. Without this branch the row is
        -- dropped by the title filter below and the document is invisible on the
        -- record it belongs to — the exact island this surface exists to remove.
        WHEN 'document' THEN (SELECT d.name FROM public.documents d
                              WHERE d.id = r.entity_id AND d.business_id = p_business_id)
        ELSE NULL
      END AS title,
      CASE r.entity_type
        WHEN 'customer' THEN (SELECT c.company FROM public.contacts c
                              WHERE c.id = r.entity_id AND c.business_id = p_business_id)
        WHEN 'deal' THEN (SELECT (d.value)::text FROM public.deals d
                          WHERE d.id = r.entity_id AND d.business_id = p_business_id)
        WHEN 'invoice' THEN (SELECT i.status FROM public.invoices i
                             WHERE i.id = r.entity_id AND i.business_id = p_business_id)
        WHEN 'payment' THEN (SELECT p.status FROM public.payments p
                             WHERE p.id = r.entity_id AND p.business_id = p_business_id)
        WHEN 'staff' THEN (SELECT COALESCE(NULLIF(s.job_title, ''), s.role) FROM public.staff s
                           WHERE s.id = r.entity_id AND s.business_id = p_business_id)
        WHEN 'task' THEN (SELECT t.status FROM public.tasks t
                          WHERE t.id = r.entity_id AND t.business_id = p_business_id)
        WHEN 'project' THEN (SELECT pr.status FROM public.projects pr
                             WHERE pr.id = r.entity_id AND pr.business_id = p_business_id)
        WHEN 'document' THEN (SELECT COALESCE(d.file_type, d.category) FROM public.documents d
                              WHERE d.id = r.entity_id AND d.business_id = p_business_id)
        ELSE NULL
      END AS subtitle
    FROM reachable r
    LEFT JOIN edges e
      ON e.target_type = r.entity_type AND e.target_id = r.entity_id
  )
  -- A neighbour whose record has been deleted is dropped rather than shown as
  -- a dangling id: the edge outlives the row, and an id is not information.
  SELECT x.entity_type, x.entity_id, x.title, x.subtitle, x.relationship, x.depth
  FROM resolved x
  WHERE x.title IS NOT NULL AND btrim(x.title) <> ''
  ORDER BY x.depth, x.entity_type, x.title
  LIMIT 50;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp;

COMMENT ON FUNCTION public.connected_records(UUID, TEXT, UUID, INTEGER) IS
'Readable relationship graph: the named records connected to a starting entity, with the relationship label and depth. Membership-guarded; read-only.';

-- Least privilege: revoke the blanket grant, then grant to authenticated only.
-- The role is checked first: on a bare Postgres (CI's migration-test image)
-- `authenticated` does not exist, and an unguarded GRANT aborts the file even
-- though the function itself was created. Supabase always has the role, so
-- this is a no-op there and the grant lands exactly as intended.
DO $$
BEGIN
  EXECUTE 'REVOKE EXECUTE ON FUNCTION public.connected_records(UUID,TEXT,UUID,INTEGER) FROM PUBLIC';
EXCEPTION WHEN undefined_function THEN NULL; WHEN undefined_object THEN NULL;
END $$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.connected_records(UUID,TEXT,UUID,INTEGER) TO authenticated';
  END IF;
EXCEPTION WHEN undefined_function THEN NULL;
END $$;
