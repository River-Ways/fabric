-- Harden Stage 3 money conversion RPC search paths and role surface.
CREATE OR REPLACE FUNCTION public.get_exchange_rate_strict(p_from_currency text,p_to_currency text,p_as_of date DEFAULT current_date)
RETURNS numeric LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
  SELECT CASE WHEN upper(p_from_currency)=upper(p_to_currency) THEN 1::numeric ELSE (
    SELECT er.rate FROM public.exchange_rates er
    WHERE upper(er.base_currency)=upper(p_from_currency) AND upper(er.target_currency)=upper(p_to_currency)
      AND er.effective_from<=p_as_of AND (er.effective_to IS NULL OR er.effective_to>=p_as_of) AND er.rate IS NOT NULL
    ORDER BY er.effective_from DESC,er.created_at DESC LIMIT 1
  ) END;
$$;

CREATE OR REPLACE FUNCTION public.convert_currency_strict(p_amount numeric,p_from_currency text,p_to_currency text,p_as_of date DEFAULT current_date)
RETURNS numeric LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
  SELECT CASE WHEN upper(p_from_currency)=upper(p_to_currency) THEN p_amount
    WHEN public.get_exchange_rate_strict(p_from_currency,p_to_currency,p_as_of) IS NULL THEN NULL
    ELSE p_amount*public.get_exchange_rate_strict(p_from_currency,p_to_currency,p_as_of) END;
$$;

REVOKE ALL ON FUNCTION public.get_exchange_rate_strict(text,text,date) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.convert_currency_strict(numeric,text,text,date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_exchange_rate_strict(text,text,date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_currency_strict(numeric,text,text,date) TO authenticated;
