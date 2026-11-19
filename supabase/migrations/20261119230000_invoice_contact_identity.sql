-- Add a stable, tenant-scoped customer identity to invoices.
-- Existing invoices remain unlinked. Do not infer identity from client_name or
-- client_email. The NOT VALID foreign key protects new/updated links while
-- historical rows remain subject to a separate audit.
--
-- PostgreSQL 15+ supports a column list for ON DELETE SET NULL.

ALTER TABLE public.invoices
  ADD COLUMN IF NOT EXISTS contact_id uuid;

-- A composite referenced key is required for tenant-matching foreign keys.
-- The primary key on contacts.id already guarantees uniqueness; this index
-- exposes the (business_id,id) pair to PostgreSQL's FK validator.
CREATE UNIQUE INDEX IF NOT EXISTS contacts_business_id_id_uidx
  ON public.contacts (business_id, id);

CREATE UNIQUE INDEX IF NOT EXISTS invoices_business_id_id_uidx
  ON public.invoices (business_id, id);

DO $migration$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.invoices'::regclass
      AND conname = 'invoices_contact_same_business_fk'
  ) THEN
    ALTER TABLE public.invoices
      ADD CONSTRAINT invoices_contact_same_business_fk
      FOREIGN KEY (business_id, contact_id)
      REFERENCES public.contacts (business_id, id)
      ON DELETE SET NULL (contact_id)
      NOT VALID;
  END IF;
END
$migration$;

COMMENT ON COLUMN public.invoices.contact_id IS
  'Optional stable CRM contact identity. Never infer or backfill from client_name or client_email.';
COMMENT ON CONSTRAINT invoices_contact_same_business_fk
  ON public.invoices IS
  'An invoice can only reference a contact in the same business; deleting the contact clears contact_id.';
