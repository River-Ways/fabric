-- Repair replay safety for two seed tables with nullable uniqueness keys.
-- Existing duplicate rows are deliberately NOT deleted: a live database with
-- duplicates must be reconciled from an evidence-backed backup/owner decision.
-- This migration fails closed before adding indexes if duplicate data exists.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.commercial_prices
    GROUP BY product_code, currency, billing_cycle, region_code
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION
      'commercial_prices contains duplicate nullable price keys; reconcile rows before applying seed-idempotency repair'
      USING ERRCODE = '23505';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.email_templates
    WHERE business_id IS NULL AND is_default IS TRUE
    GROUP BY template_type
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION
      'email_templates contains duplicate default templates; reconcile rows before applying seed-idempotency repair'
      USING ERRCODE = '23505';
  END IF;
END;
$$;

-- PostgreSQL's ordinary UNIQUE treats NULL values as distinct. These indexes
-- make the NULL region/default-business keys conflict as the seed statements
-- expect, without changing tenant-specific email template uniqueness.
CREATE UNIQUE INDEX IF NOT EXISTS commercial_prices_key_nulls_not_distinct
  ON public.commercial_prices
  (product_code, currency, billing_cycle, region_code)
  NULLS NOT DISTINCT;

CREATE UNIQUE INDEX IF NOT EXISTS email_templates_default_type_unique
  ON public.email_templates (template_type)
  WHERE business_id IS NULL AND is_default IS TRUE;
