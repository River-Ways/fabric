-- Enforce same-business relationships for Customer Success records.
-- Existing rows are intentionally NOT VALIDated in this migration. PostgreSQL
-- enforces each constraint for new/updated rows; historical rows can be audited
-- and the constraints validated in a later, separately verified migration.
--
-- PostgreSQL 15+ supports a column list for ON DELETE SET NULL. Production and
-- supported replay targets are PostgreSQL 15/17.

CREATE UNIQUE INDEX IF NOT EXISTS contacts_business_id_id_uidx
  ON public.contacts (business_id, id);

CREATE UNIQUE INDEX IF NOT EXISTS staff_business_id_id_uidx
  ON public.staff (business_id, id);

CREATE UNIQUE INDEX IF NOT EXISTS customer_success_accounts_business_id_id_uidx
  ON public.customer_success_accounts (business_id, id);

DO $migration$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.customer_success_accounts'::regclass
      AND conname = 'customer_success_accounts_contact_same_business_fk'
  ) THEN
    ALTER TABLE public.customer_success_accounts
      ADD CONSTRAINT customer_success_accounts_contact_same_business_fk
      FOREIGN KEY (business_id, contact_id)
      REFERENCES public.contacts (business_id, id)
      ON DELETE CASCADE
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.customer_success_accounts'::regclass
      AND conname = 'customer_success_accounts_owner_same_business_fk'
  ) THEN
    ALTER TABLE public.customer_success_accounts
      ADD CONSTRAINT customer_success_accounts_owner_same_business_fk
      FOREIGN KEY (business_id, owner_id)
      REFERENCES public.staff (business_id, id)
      ON DELETE SET NULL (owner_id)
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.customer_success_actions'::regclass
      AND conname = 'customer_success_actions_account_same_business_fk'
  ) THEN
    ALTER TABLE public.customer_success_actions
      ADD CONSTRAINT customer_success_actions_account_same_business_fk
      FOREIGN KEY (business_id, success_account_id)
      REFERENCES public.customer_success_accounts (business_id, id)
      ON DELETE CASCADE
      NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.customer_success_actions'::regclass
      AND conname = 'customer_success_actions_owner_same_business_fk'
  ) THEN
    ALTER TABLE public.customer_success_actions
      ADD CONSTRAINT customer_success_actions_owner_same_business_fk
      FOREIGN KEY (business_id, owner_id)
      REFERENCES public.staff (business_id, id)
      ON DELETE SET NULL (owner_id)
      NOT VALID;
  END IF;
END
$migration$;

COMMENT ON CONSTRAINT customer_success_accounts_contact_same_business_fk
  ON public.customer_success_accounts IS
  'A customer success account can only reference a contact in the same business.';

COMMENT ON CONSTRAINT customer_success_accounts_owner_same_business_fk
  ON public.customer_success_accounts IS
  'A customer success account can only be assigned to staff in the same business.';

COMMENT ON CONSTRAINT customer_success_actions_account_same_business_fk
  ON public.customer_success_actions IS
  'A customer success action can only reference an account in the same business.';

COMMENT ON CONSTRAINT customer_success_actions_owner_same_business_fk
  ON public.customer_success_actions IS
  'A customer success action can only be assigned to staff in the same business.';
