-- ============================================================================
-- create_invoice invoice-number collision closure
-- ============================================================================
-- DEFECT
-- ------
-- create_invoice builds its fallback invoice number from a SECOND-granularity
-- timestamp:
--
--   v_invoice_number := COALESCE(p_invoice_number, 'INV-' || to_char(NOW(),'YYMMDDHHMISS'));
--
-- while `invoices` carries a partial unique index over the same pair:
--
--   CREATE UNIQUE INDEX invoices_business_number_idx
--     ON public.invoices (business_id, invoice_number)
--     WHERE invoice_number IS NOT NULL;
--
-- Two invoices created for one business within the same second therefore share a
-- number and the second INSERT aborts with
--
--   duplicate key value violates unique constraint "invoices_business_number_idx"
--
-- Measured on the production-shape replica after convergence: the second of two
-- create_invoice calls in the same second raises, and the caller gets a database
-- error rather than an invoice. A double-submitted form, a retried request, or
-- two staff members invoicing at once is enough to trigger it. This is on the
-- primary "create an invoice" journey -- src/pages/FinanceNigeria.tsx.
--
-- The chain already ships the correct mechanism and create_invoice is the only
-- path that never adopted it:
--
--   generate_invoice_number(p_business_id)
--     -> v_prefix || '-' || to_char(now(),'YYYY') || '-' || lpad(nextval(...),6,'0')
--
-- It draws from public.invoice_number_seq, so it cannot collide. The sibling
-- invoice path, create_idempotent_invoice, already calls it:
--
--   values (p_business_id, public.generate_invoice_number(p_business_id), ...)
--
-- FIX
-- ---
-- Point create_invoice's fallback at the same generator. A caller-supplied
-- p_invoice_number still wins, exactly as before, so an operator who types their
-- own number keeps it; only the generated default changes. The generator is
-- SECURITY DEFINER and owned by the same role as create_invoice, so the call is
-- privileged identically, and it re-checks membership on the same v_bid the
-- enclosing function already resolved.
--
-- Format note: the generated shape changes from INV-YYMMDDHHMISS to
-- <PREFIX>-YYYY-NNNNNN. That is not a contract -- invoice_number is display-only
-- in the app (PDF text and a table cell); nothing parses it. The sibling
-- generator already emits this shape, so the two paths become consistent.
--
-- Idempotent: the rewrite is keyed on the exact legacy line, so a second apply
-- matches nothing and is a no-op. It runs last so it sees create_invoice after
-- the tenant-guard closure has rewritten the guard line; the two touch different
-- statements and neither depends on the other.
-- ============================================================================

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- The generator this closure calls is NOT defined anywhere in the repository
-- chain. It exists only on the production database, created out of band: a
-- read-only probe resolves public.generate_invoice_number(uuid) and the
-- public.invoice_number_seq sequence it draws from, while a full 504-migration
-- replay defines neither. That makes the candidate non-self-sufficient the
-- moment it depends on them, so reproduce both here, matching the production
-- definitions exactly.
--
-- The sequence is created first with production's parameters. On production it
-- already holds its reserved range, so the CREATE is guarded and the live
-- sequence is left untouched: a real invoice number must never be reissued.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.invoice_number_seq') IS NULL THEN
    CREATE SEQUENCE public.invoice_number_seq
      AS bigint
      START WITH 1
      INCREMENT BY 1
      MINVALUE 1
      MAXVALUE 9223372036854775807
      CACHE 1
      NO CYCLE;
    RAISE NOTICE 'invoice_number_collision_closure: created public.invoice_number_seq';
  ELSE
    RAISE NOTICE 'invoice_number_collision_closure: public.invoice_number_seq already present, left as is';
  END IF;
END $$;

-- Same body and the same SECURITY DEFINER / search_path as production's. It
-- re-checks membership on the business it numbers, which create_invoice has
-- already resolved, so the check is redundant there rather than load-bearing.
CREATE OR REPLACE FUNCTION public.generate_invoice_number(p_business_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_prefix text;
  v_num    bigint;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  SELECT upper(left(regexp_replace(coalesce(name, 'BUSINESS'), '[^A-Za-z0-9]', '', 'g'), 6))
    INTO v_prefix
    FROM public.businesses
   WHERE id = p_business_id;
  IF v_prefix IS NULL OR v_prefix = '' THEN
    v_prefix := 'BUSINESS';
  END IF;
  v_num := nextval('public.invoice_number_seq');
  RETURN v_prefix || '-' || to_char(now(), 'YYYY') || '-' || lpad(v_num::text, 6, '0');
END;
$function$;

-- Production grants EXECUTE to service_role only (acl {postgres=X,service_role=X});
-- authenticated reaches it solely through the SECURITY DEFINER callers. Preserve
-- that: widening it here would expose a membership-checking RPC to every client.
REVOKE ALL ON FUNCTION public.generate_invoice_number(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.generate_invoice_number(uuid) TO service_role;

-- Usage on the sequence is needed only inside the DEFINER function, so the
-- client-facing grant is revoked rather than reproduced.
REVOKE ALL ON SEQUENCE public.invoice_number_seq FROM PUBLIC, anon;
REVOKE ALL ON SEQUENCE public.invoice_number_seq FROM authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.invoice_number_seq TO service_role;

DO $$
DECLARE
  d        text;
  v_before text;
  v_after  text;
  v_legacy constant text :=
    'COALESCE(p_invoice_number,''INV-''||to_char(NOW(),''YYMMDDHHMISS''))';
  v_fixed  constant text :=
    'COALESCE(p_invoice_number, public.generate_invoice_number(v_bid))';
BEGIN
  -- Guarded: a database without create_invoice, or without the generator the
  -- replacement calls, is left untouched rather than aborted.
  IF to_regprocedure('public.create_invoice(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamp with time zone,boolean,text,text,uuid,uuid)') IS NULL THEN
    RAISE NOTICE 'invoice_number_collision_closure: create_invoice not present, nothing to do';
    RETURN;
  END IF;

  IF to_regprocedure('public.generate_invoice_number(uuid)') IS NULL THEN
    RAISE NOTICE 'invoice_number_collision_closure: generate_invoice_number absent, nothing to do';
    RETURN;
  END IF;

  SELECT pg_get_functiondef(p.oid) INTO d
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'create_invoice'
  LIMIT 1;

  IF d IS NULL THEN
    RAISE NOTICE 'invoice_number_collision_closure: no definition found, nothing to do';
    RETURN;
  END IF;

  IF position(v_legacy IN d) = 0 THEN
    -- Already corrected, or a shape this closure does not recognise. The
    -- assertion below decides whether that is acceptable.
    RAISE NOTICE 'invoice_number_collision_closure: legacy expression absent, skipping rewrite';
  ELSE
    v_before := d;
    d := replace(d, v_legacy, v_fixed);
    IF d = v_before THEN
      RAISE EXCEPTION 'invoice_number_collision_closure: replacement did not change the definition'
        USING ERRCODE = '23514';
    END IF;
    EXECUTE d;
    RAISE NOTICE 'invoice_number_collision_closure: create_invoice now generates collision-free numbers';
  END IF;

  -- Fail closed: a create_invoice that still generates its default from a
  -- second-granularity timestamp will collide again, so refuse to report success.
  SELECT prosrc INTO v_after
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'create_invoice'
  LIMIT 1;

  IF v_after LIKE '%to_char(NOW(),''YYMMDDHHMISS'')%'
     OR v_after LIKE '%to_char(now(),''YYMMDDHHMISS'')%' THEN
    RAISE EXCEPTION
      'create_invoice still derives its invoice number from a second-granularity timestamp; it will collide on invoices_business_number_idx'
      USING ERRCODE = '23514';
  END IF;

  IF position('generate_invoice_number(v_bid)' IN v_after) = 0 THEN
    RAISE EXCEPTION
      'create_invoice does not use generate_invoice_number(v_bid); the collision closure did not take effect'
      USING ERRCODE = '23514';
  END IF;
END $$;

-- Assert the generator cannot collide: it must draw from the sequence, not the
-- clock.
DO $$
DECLARE
  v_src text;
BEGIN
  IF to_regprocedure('public.generate_invoice_number(uuid)') IS NULL THEN
    RETURN;
  END IF;
  SELECT prosrc INTO v_src
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'generate_invoice_number'
  LIMIT 1;

  IF v_src IS NULL OR position('nextval' IN lower(v_src)) = 0 THEN
    RAISE EXCEPTION
      'generate_invoice_number no longer draws from a sequence; it is no longer collision-free'
      USING ERRCODE = '23514';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
