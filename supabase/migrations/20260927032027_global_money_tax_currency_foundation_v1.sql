-- Stage 3: global money, currency and tax foundation.
-- ISO 4217 identifies currency codes/minor units; CLDR/Intl owns presentation.
-- Rates and tax rules remain time-effective business/regulatory data.

CREATE TABLE IF NOT EXISTS public.currency_catalog (
  code text PRIMARY KEY CHECK (code ~ '^[A-Z]{3}$'),
  numeric_code text,
  name text NOT NULL,
  symbol text,
  minor_units smallint NOT NULL CHECK (minor_units BETWEEN 0 AND 4),
  is_active boolean NOT NULL DEFAULT true,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.currency_catalog ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS currency_catalog_authenticated_read ON public.currency_catalog;
CREATE POLICY currency_catalog_authenticated_read ON public.currency_catalog
  FOR SELECT TO authenticated USING (is_active);
REVOKE ALL ON public.currency_catalog FROM anon;
GRANT SELECT ON public.currency_catalog TO authenticated;

INSERT INTO public.currency_catalog(code,numeric_code,name,symbol,minor_units) VALUES
('AED','784','UAE Dirham','د.إ',2),('AUD','036','Australian Dollar','A$',2),('BDT','050','Bangladeshi Taka','৳',2),('BHD','048','Bahraini Dinar','د.ب',3),
('BRL','986','Brazilian Real','R$',2),('CAD','124','Canadian Dollar','CA$',2),('CHF','756','Swiss Franc','CHF',2),('CNY','156','Chinese Yuan','¥',2),
('COP','170','Colombian Peso','COL$',2),('CZK','203','Czech Koruna','Kč',2),('DKK','208','Danish Krone','kr',2),('DZD','012','Algerian Dinar','دج',2),
('EGP','818','Egyptian Pound','E£',2),('EUR','978','Euro','€',2),('GBP','826','Pound Sterling','£',2),('GHS','936','Ghanaian Cedi','GH₵',2),
('HKD','344','Hong Kong Dollar','HK$',2),('IDR','360','Indonesian Rupiah','Rp',2),('ILS','376','Israeli New Shekel','₪',2),('INR','356','Indian Rupee','₹',2),
('JPY','392','Japanese Yen','¥',0),('KES','404','Kenyan Shilling','KSh',2),('KRW','410','South Korean Won','₩',0),('KWD','414','Kuwaiti Dinar','د.ك',3),
('MAD','504','Moroccan Dirham','د.م.',2),('MXN','484','Mexican Peso','MX$',2),('MYR','458','Malaysian Ringgit','RM',2),('NGN','566','Nigerian Naira','₦',2),
('NOK','578','Norwegian Krone','kr',2),('NPR','524','Nepalese Rupee','रू',2),('OMR','512','Omani Rial','ر.ع.',3),('PHP','608','Philippine Peso','₱',2),
('PKR','586','Pakistani Rupee','₨',2),('PLN','985','Polish Zloty','zł',2),('QAR','634','Qatari Riyal','ر.ق',2),('RUB','643','Russian Ruble','₽',2),
('SAR','682','Saudi Riyal','ر.س',2),('SEK','752','Swedish Krona','kr',2),('SGD','702','Singapore Dollar','S$',2),('THB','764','Thai Baht','฿',2),
('TRY','949','Turkish Lira','₺',2),('TZS','834','Tanzanian Shilling','TSh',2),('UAH','980','Ukrainian Hryvnia','₴',2),('USD','840','US Dollar','$',2),
('VND','704','Vietnamese Dong','₫',0),('ZAR','710','South African Rand','R',2)
ON CONFLICT (code) DO UPDATE SET name=excluded.name,symbol=excluded.symbol,minor_units=excluded.minor_units,numeric_code=excluded.numeric_code,is_active=true,updated_at=now()
where not (currency_catalog.name is not distinct from (excluded.name) and currency_catalog.symbol is not distinct from (excluded.symbol) and currency_catalog.minor_units is not distinct from (excluded.minor_units) and currency_catalog.numeric_code is not distinct from (excluded.numeric_code) and currency_catalog.is_active is not distinct from (true));

-- Production had a drifted exchange_rates shell; restore its canonical contract.
ALTER TABLE public.exchange_rates
  ADD COLUMN IF NOT EXISTS base_currency text,
  ADD COLUMN IF NOT EXISTS target_currency text,
  ADD COLUMN IF NOT EXISTS rate numeric(20,10),
  ADD COLUMN IF NOT EXISTS inverse_rate numeric(20,10),
  ADD COLUMN IF NOT EXISTS source text DEFAULT 'manual',
  ADD COLUMN IF NOT EXISTS effective_from date,
  ADD COLUMN IF NOT EXISTS effective_to date,
  ADD COLUMN IF NOT EXISTS created_by uuid;
CREATE INDEX IF NOT EXISTS idx_exchange_pair ON public.exchange_rates(base_currency,target_currency);
CREATE INDEX IF NOT EXISTS idx_exchange_date ON public.exchange_rates(effective_from DESC);

-- Connect financial records to legal/reporting dimensions without breaking
-- historical rows; all new writes are checked by the trigger below.
ALTER TABLE public.accounts ADD COLUMN IF NOT EXISTS legal_entity_id uuid;
ALTER TABLE public.accounts ADD COLUMN IF NOT EXISTS operating_unit_id uuid;
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS legal_entity_id uuid;
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS operating_unit_id uuid;
ALTER TABLE public.journal_lines ADD COLUMN IF NOT EXISTS legal_entity_id uuid;
ALTER TABLE public.journal_lines ADD COLUMN IF NOT EXISTS operating_unit_id uuid;
ALTER TABLE public.invoices ADD COLUMN IF NOT EXISTS legal_entity_id uuid;
ALTER TABLE public.invoices ADD COLUMN IF NOT EXISTS operating_unit_id uuid;
ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS legal_entity_id uuid;
ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS operating_unit_id uuid;

UPDATE public.accounts a SET legal_entity_id=le.id FROM public.legal_entities le WHERE a.legal_entity_id IS NULL AND le.business_id=a.business_id;
UPDATE public.accounts a SET operating_unit_id=(SELECT ou.id FROM public.operating_units ou WHERE ou.business_id=a.business_id AND ou.status='active' ORDER BY ou.created_at LIMIT 1) WHERE a.operating_unit_id IS NULL;
UPDATE public.journal_entries j SET legal_entity_id=le.id FROM public.legal_entities le WHERE j.legal_entity_id IS NULL AND le.business_id=j.business_id;
UPDATE public.journal_entries j SET operating_unit_id=(SELECT ou.id FROM public.operating_units ou WHERE ou.business_id=j.business_id AND ou.status='active' ORDER BY ou.created_at LIMIT 1) WHERE j.operating_unit_id IS NULL;
UPDATE public.journal_lines j SET legal_entity_id=le.id FROM public.legal_entities le WHERE j.legal_entity_id IS NULL AND le.business_id=j.business_id;
UPDATE public.journal_lines j SET operating_unit_id=(SELECT ou.id FROM public.operating_units ou WHERE ou.business_id=j.business_id AND ou.status='active' ORDER BY ou.created_at LIMIT 1) WHERE j.operating_unit_id IS NULL;
UPDATE public.invoices i SET legal_entity_id=le.id FROM public.legal_entities le WHERE i.legal_entity_id IS NULL AND le.business_id=i.business_id;
UPDATE public.invoices i SET operating_unit_id=(SELECT ou.id FROM public.operating_units ou WHERE ou.business_id=i.business_id AND ou.status='active' ORDER BY ou.created_at LIMIT 1) WHERE i.operating_unit_id IS NULL;
UPDATE public.payments p SET legal_entity_id=le.id FROM public.legal_entities le WHERE p.legal_entity_id IS NULL AND le.business_id=p.business_id;
UPDATE public.payments p SET operating_unit_id=(SELECT ou.id FROM public.operating_units ou WHERE ou.business_id=p.business_id AND ou.status='active' ORDER BY ou.created_at LIMIT 1) WHERE p.operating_unit_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_accounts_legal_entity ON public.accounts(legal_entity_id);
CREATE INDEX IF NOT EXISTS idx_accounts_operating_unit ON public.accounts(operating_unit_id);
CREATE INDEX IF NOT EXISTS idx_journal_entries_legal_entity ON public.journal_entries(legal_entity_id);
CREATE INDEX IF NOT EXISTS idx_journal_entries_operating_unit ON public.journal_entries(operating_unit_id);
CREATE INDEX IF NOT EXISTS idx_journal_lines_legal_entity ON public.journal_lines(legal_entity_id);
CREATE INDEX IF NOT EXISTS idx_journal_lines_operating_unit ON public.journal_lines(operating_unit_id);
CREATE INDEX IF NOT EXISTS idx_invoices_legal_entity ON public.invoices(legal_entity_id);
CREATE INDEX IF NOT EXISTS idx_invoices_operating_unit ON public.invoices(operating_unit_id);
CREATE INDEX IF NOT EXISTS idx_payments_legal_entity ON public.payments(legal_entity_id);
CREATE INDEX IF NOT EXISTS idx_payments_operating_unit ON public.payments(operating_unit_id);

CREATE OR REPLACE FUNCTION public.validate_finance_global_dimensions()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_le_business uuid; v_ou_business uuid; v_ou_org uuid; v_business_org uuid;
BEGIN
  IF NEW.business_id IS NULL THEN RETURN NEW; END IF;
  SELECT organization_id INTO v_business_org FROM public.businesses WHERE id=NEW.business_id;
  IF NEW.legal_entity_id IS NOT NULL THEN
    SELECT business_id INTO v_le_business FROM public.legal_entities WHERE id=NEW.legal_entity_id;
    IF v_le_business IS NOT NULL AND v_le_business<>NEW.business_id THEN RAISE EXCEPTION 'Finance legal entity must belong to the same business.' USING ERRCODE='23514'; END IF;
    IF v_le_business IS NULL THEN
      SELECT organization_id INTO v_ou_org FROM public.legal_entities WHERE id=NEW.legal_entity_id;
      IF v_ou_org IS DISTINCT FROM v_business_org THEN RAISE EXCEPTION 'Finance legal entity must belong to the same organization.' USING ERRCODE='23514'; END IF;
    END IF;
  END IF;
  IF NEW.operating_unit_id IS NOT NULL THEN
    SELECT business_id,organization_id INTO v_ou_business,v_ou_org FROM public.operating_units WHERE id=NEW.operating_unit_id;
    IF v_ou_business IS NOT NULL AND v_ou_business<>NEW.business_id THEN RAISE EXCEPTION 'Finance operating unit must belong to the same business.' USING ERRCODE='23514'; END IF;
    IF v_ou_business IS NULL AND v_ou_org IS DISTINCT FROM v_business_org THEN RAISE EXCEPTION 'Finance operating unit must belong to the same organization.' USING ERRCODE='23514'; END IF;
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.validate_finance_global_dimensions() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS validate_accounts_global_dimensions ON public.accounts;
CREATE TRIGGER validate_accounts_global_dimensions BEFORE INSERT OR UPDATE ON public.accounts FOR EACH ROW EXECUTE FUNCTION public.validate_finance_global_dimensions();
DROP TRIGGER IF EXISTS validate_journal_entries_global_dimensions ON public.journal_entries;
CREATE TRIGGER validate_journal_entries_global_dimensions BEFORE INSERT OR UPDATE ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION public.validate_finance_global_dimensions();
DROP TRIGGER IF EXISTS validate_journal_lines_global_dimensions ON public.journal_lines;
CREATE TRIGGER validate_journal_lines_global_dimensions BEFORE INSERT OR UPDATE ON public.journal_lines FOR EACH ROW EXECUTE FUNCTION public.validate_finance_global_dimensions();
DROP TRIGGER IF EXISTS validate_invoices_global_dimensions ON public.invoices;
CREATE TRIGGER validate_invoices_global_dimensions BEFORE INSERT OR UPDATE ON public.invoices FOR EACH ROW EXECUTE FUNCTION public.validate_finance_global_dimensions();
DROP TRIGGER IF EXISTS validate_payments_global_dimensions ON public.payments;
CREATE TRIGGER validate_payments_global_dimensions BEFORE INSERT OR UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.validate_finance_global_dimensions();

ALTER TABLE public.legal_entities
  ADD COLUMN IF NOT EXISTS tax_country_code text,
  ADD COLUMN IF NOT EXISTS tax_regime_code text,
  ADD COLUMN IF NOT EXISTS tax_registration_status text NOT NULL DEFAULT 'not_configured'
    CHECK (tax_registration_status IN ('not_configured','registered','exempt','pending'));
UPDATE public.legal_entities le SET tax_country_code=COALESCE(le.tax_country_code,le.country_code), tax_regime_code=COALESCE(le.tax_regime_code,CASE WHEN le.country_code='NG' THEN 'VAT' ELSE 'LOCAL' END)
WHERE le.tax_country_code IS NULL OR le.tax_regime_code IS NULL;

CREATE TABLE IF NOT EXISTS public.tax_rules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  legal_entity_id uuid NOT NULL REFERENCES public.legal_entities(id) ON DELETE CASCADE,
  tax_type text NOT NULL, code text NOT NULL, name text NOT NULL,
  rate_bps integer NOT NULL CHECK (rate_bps BETWEEN 0 AND 10000),
  is_compound boolean NOT NULL DEFAULT false, is_recoverable boolean NOT NULL DEFAULT false,
  effective_from date NOT NULL DEFAULT current_date, effective_to date,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (effective_to IS NULL OR effective_to>=effective_from), UNIQUE(legal_entity_id,code,effective_from)
);
ALTER TABLE public.tax_rules ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS tax_rules_member_read ON public.tax_rules;
CREATE POLICY tax_rules_member_read ON public.tax_rules FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.legal_entities le JOIN public.organization_memberships om ON om.organization_id=le.organization_id
          WHERE le.id=tax_rules.legal_entity_id AND om.user_id=(select auth.uid()) AND om.is_active)
);
REVOKE ALL ON public.tax_rules FROM anon; GRANT SELECT ON public.tax_rules TO authenticated;
INSERT INTO public.tax_rules(legal_entity_id,tax_type,code,name,rate_bps,effective_from,metadata)
SELECT le.id,tc.tax_type,lower(regexp_replace(tc.tax_type,'[^a-zA-Z0-9]+','_','g')) || '_' || lower(regexp_replace(tc.name,'[^a-zA-Z0-9]+','_','g')),
       tc.name,round(tc.rate_percentage*100)::integer,current_date,jsonb_build_object('source','tax_configurations','business_id',tc.business_id)
FROM public.tax_configurations tc JOIN public.legal_entities le ON le.business_id=tc.business_id
WHERE tc.is_active ON CONFLICT DO NOTHING;
CREATE INDEX IF NOT EXISTS idx_tax_rules_entity_type_date ON public.tax_rules(legal_entity_id,tax_type,effective_from DESC);

CREATE OR REPLACE FUNCTION public.resolve_tax_rule(p_legal_entity_id uuid,p_tax_type text,p_as_of date DEFAULT current_date)
RETURNS TABLE(id uuid,code text,name text,rate_bps integer,is_compound boolean,is_recoverable boolean)
LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
  SELECT tr.id,tr.code,tr.name,tr.rate_bps,tr.is_compound,tr.is_recoverable
  FROM public.tax_rules tr JOIN public.legal_entities le ON le.id=tr.legal_entity_id
  WHERE tr.legal_entity_id=p_legal_entity_id AND lower(tr.tax_type)=lower(p_tax_type) AND tr.effective_from<=p_as_of
    AND (tr.effective_to IS NULL OR tr.effective_to>=p_as_of)
    AND EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=le.organization_id AND om.user_id=(select auth.uid()) AND om.is_active)
  ORDER BY tr.effective_from DESC LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.resolve_tax_rule(uuid,text,date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.resolve_tax_rule(uuid,text,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_exchange_rate_strict(p_from_currency text,p_to_currency text,p_as_of date DEFAULT current_date)
RETURNS numeric LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
  SELECT CASE WHEN upper(p_from_currency)=upper(p_to_currency) THEN 1::numeric ELSE (
    SELECT er.rate FROM public.exchange_rates er
    WHERE upper(er.base_currency)=upper(p_from_currency) AND upper(er.target_currency)=upper(p_to_currency)
      AND er.effective_from<=p_as_of AND (er.effective_to IS NULL OR er.effective_to>=p_as_of) AND er.rate IS NOT NULL
    ORDER BY er.effective_from DESC,er.created_at DESC LIMIT 1
  ) END;
$$;
REVOKE ALL ON FUNCTION public.get_exchange_rate_strict(text,text,date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_exchange_rate_strict(text,text,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.convert_currency_strict(p_amount numeric,p_from_currency text,p_to_currency text,p_as_of date DEFAULT current_date)
RETURNS numeric LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
  SELECT CASE WHEN upper(p_from_currency)=upper(p_to_currency) THEN p_amount
    WHEN public.get_exchange_rate_strict(p_from_currency,p_to_currency,p_as_of) IS NULL THEN NULL
    ELSE p_amount*public.get_exchange_rate_strict(p_from_currency,p_to_currency,p_as_of) END;
$$;
REVOKE ALL ON FUNCTION public.convert_currency_strict(numeric,text,text,date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.convert_currency_strict(numeric,text,text,date) TO authenticated;

COMMENT ON TABLE public.currency_catalog IS 'Avenize currency reference catalog using ISO 4217 identifiers; presentation follows CLDR/Intl.';
COMMENT ON TABLE public.tax_rules IS 'Legal-entity-scoped, effective-dated tax rules; no country tax is hard-coded into application logic.';
