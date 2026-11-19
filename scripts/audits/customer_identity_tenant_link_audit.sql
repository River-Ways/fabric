-- Read-only pre-validation audit for the tenant-scoped identity constraints.
-- Run after the identity migrations and before any VALIDATE CONSTRAINT step:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f scripts/audits/customer_identity_tenant_link_audit.sql
-- This script does not modify data. It reports counts only; it does not expose
-- customer names, email addresses, contract text, or other personal data.
-- A zero count is required for every relationship before validating its FK.

BEGIN TRANSACTION READ ONLY;

WITH relationships(relationship, constraint_name) AS (
  VALUES
    ('invoices.contact_id', 'invoices_contact_same_business_fk'),
    ('legal_contracts.contact_id', 'legal_contracts_contact_same_business_fk'),
    ('customer_success_accounts.contact_id', 'customer_success_accounts_contact_same_business_fk'),
    ('customer_success_accounts.owner_id', 'customer_success_accounts_owner_same_business_fk'),
    ('customer_success_actions.success_account_id', 'customer_success_actions_account_same_business_fk'),
    ('customer_success_actions.owner_id', 'customer_success_actions_owner_same_business_fk')
),
violations(relationship, record_id) AS (
  SELECT 'invoices.contact_id', i.id
  FROM public.invoices i
  LEFT JOIN public.contacts c ON c.id = i.contact_id
  WHERE i.contact_id IS NOT NULL
    AND (c.id IS NULL OR c.business_id IS DISTINCT FROM i.business_id)

  UNION ALL

  SELECT 'legal_contracts.contact_id', lc.id
  FROM public.legal_contracts lc
  LEFT JOIN public.contacts c ON c.id = lc.contact_id
  WHERE lc.contact_id IS NOT NULL
    AND (c.id IS NULL OR c.business_id IS DISTINCT FROM lc.business_id)

  UNION ALL

  SELECT 'customer_success_accounts.contact_id', a.id
  FROM public.customer_success_accounts a
  LEFT JOIN public.contacts c ON c.id = a.contact_id
  WHERE a.contact_id IS NOT NULL
    AND (c.id IS NULL OR c.business_id IS DISTINCT FROM a.business_id)

  UNION ALL

  SELECT 'customer_success_accounts.owner_id', a.id
  FROM public.customer_success_accounts a
  LEFT JOIN public.staff s ON s.id = a.owner_id
  WHERE a.owner_id IS NOT NULL
    AND (s.id IS NULL OR s.business_id IS DISTINCT FROM a.business_id)

  UNION ALL

  SELECT 'customer_success_actions.success_account_id', a.id
  FROM public.customer_success_actions a
  LEFT JOIN public.customer_success_accounts sa ON sa.id = a.success_account_id
  WHERE a.success_account_id IS NOT NULL
    AND (sa.id IS NULL OR sa.business_id IS DISTINCT FROM a.business_id)

  UNION ALL

  SELECT 'customer_success_actions.owner_id', a.id
  FROM public.customer_success_actions a
  LEFT JOIN public.staff s ON s.id = a.owner_id
  WHERE a.owner_id IS NOT NULL
    AND (s.id IS NULL OR s.business_id IS DISTINCT FROM a.business_id)
),
counts AS (
  SELECT relationship, count(*)::bigint AS violation_count
  FROM violations
  GROUP BY relationship
)
SELECT
  r.relationship,
  r.constraint_name,
  COALESCE(c.violation_count, 0) AS violation_count,
  CASE WHEN COALESCE(c.violation_count, 0) = 0
    THEN 'READY_FOR_REVIEW'
    ELSE 'REQUIRES_RECONCILIATION'
  END AS audit_result
FROM relationships r
LEFT JOIN counts c USING (relationship)
ORDER BY r.relationship;

ROLLBACK;
