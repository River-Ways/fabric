-- Add stable CRM identity to legal contracts without guessing legacy matches.
ALTER TABLE public.legal_contracts
  ADD COLUMN IF NOT EXISTS contact_id uuid;

CREATE UNIQUE INDEX IF NOT EXISTS contacts_business_id_id_uidx
  ON public.contacts (business_id, id);

CREATE UNIQUE INDEX IF NOT EXISTS legal_contracts_business_id_id_uidx
  ON public.legal_contracts (business_id, id);

DO $migration$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.legal_contracts'::regclass
      AND conname = 'legal_contracts_contact_same_business_fk'
  ) THEN
    ALTER TABLE public.legal_contracts
      ADD CONSTRAINT legal_contracts_contact_same_business_fk
      FOREIGN KEY (business_id, contact_id)
      REFERENCES public.contacts (business_id, id)
      ON DELETE SET NULL (contact_id)
      NOT VALID;
  END IF;
END
$migration$;

COMMENT ON COLUMN public.legal_contracts.contact_id IS
  'Optional stable CRM contact identity. Do not infer or backfill from counterparty text.';
COMMENT ON CONSTRAINT legal_contracts_contact_same_business_fk
  ON public.legal_contracts IS
  'A legal contract can only reference a contact in the same business.';
