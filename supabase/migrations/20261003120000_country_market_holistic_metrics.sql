-- 20261003120000_country_market_holistic_metrics.sql
-- Extend country-to-country analysis across CRM, Finance, Operations and HR evidence.

CREATE OR REPLACE FUNCTION public.country_market_analysis(p_business_id uuid, p_target_country text, p_source_country text DEFAULT NULL::text, p_days integer DEFAULT 365)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_source_country text; v_industry text; v_currency text;
  v_days integer := greatest(30, least(coalesce(p_days,365),3650));
  v_revenue numeric := 0; v_pipeline numeric := 0; v_won_deals integer := 0; v_total_closed integer := 0;
  v_customers integer := 0; v_overdue numeric := 0; v_inventory_value numeric := 0; v_employee_count integer := 0;
  v_cash_income numeric := 0; v_cash_expense numeric := 0; v_net_cash numeric := 0;
  v_active_projects integer := 0; v_overdue_tasks integer := 0; v_open_purchase_orders numeric := 0; v_payroll numeric := 0;
  v_target_customer_count integer := 0; v_target_lead_count integer := 0; v_target_revenue numeric := 0; v_target_deal_count integer := 0;
  v_target_signals jsonb := '[]'::jsonb; v_gaps jsonb := '[]'::jsonb; v_opportunities jsonb := '[]'::jsonb; v_evidence jsonb := '[]'::jsonb;
begin
  if not exists (select 1 from public.staff s where s.business_id=p_business_id and s.user_id=auth.uid() and s.active=true)
    then raise exception 'Not authorized for this business'; end if;

  select coalesce(nullif(upper(p_source_country),''),nullif(upper(b.operating_country_code),''),nullif(upper(b.legal_country_code),''),'NG'),
         b.industry,coalesce(nullif(b.base_currency,''),'USD')
    into v_source_country,v_industry,v_currency
    from public.businesses b where b.id=p_business_id;

  select coalesce(sum(i.total) filter (where lower(coalesce(i.status,''))='paid'),0),
         coalesce(sum(i.balance) filter (where coalesce(i.balance,0)>0 and i.due_date<current_date
           and lower(coalesce(i.status,'')) not in ('paid','cancelled','canceled')),0)
    into v_revenue,v_overdue
    from public.invoices i where i.business_id=p_business_id and i.created_at>=now()-make_interval(days=>v_days);

  select coalesce(sum(d.value) filter (where lower(coalesce(d.stage,'')) not in ('won','lost','closed_won','closed-won','closed_lost','closed-lost')),0),
         count(*) filter (where lower(coalesce(d.stage,'')) in ('won','closed_won','closed-won')),
         count(*) filter (where lower(coalesce(d.stage,'')) in ('won','lost','closed_won','closed-won','closed_lost','closed-lost'))
    into v_pipeline,v_won_deals,v_total_closed
    from public.deals d where d.business_id=p_business_id and d.created_at>=now()-make_interval(days=>v_days);

  select count(*) into v_customers from public.contacts c where c.business_id=p_business_id and c.created_at>=now()-make_interval(days=>v_days);
  select coalesce(sum(greatest(coalesce(pr.price,0)-coalesce(pr.cost,0),0)*greatest(coalesce(pr.stock,0),0)),0) into v_inventory_value from public.products pr where pr.business_id=p_business_id;
  select count(*) into v_employee_count from public.staff s where s.business_id=p_business_id and s.active=true;

  select coalesce(sum(case when lower(coalesce(c.type,''))='income' then c.amount else 0 end),0),
         coalesce(sum(case when lower(coalesce(c.type,''))='expense' then c.amount else 0 end),0)
    into v_cash_income,v_cash_expense
    from public.cashflow_entries c where c.business_id=p_business_id and c.date>=current_date-v_days;
  v_net_cash:=v_cash_income-v_cash_expense;

  select count(*) into v_active_projects from public.projects p where p.business_id=p_business_id
    and lower(coalesce(p.status,'')) not in ('completed','complete','closed','cancelled','canceled','archived');
  select count(*) into v_overdue_tasks from public.tasks t where t.business_id=p_business_id and coalesce(t.completed,false)=false and t.due_date<now();
  select coalesce(sum(po.total_amount),0) into v_open_purchase_orders from public.purchase_orders po where po.business_id=p_business_id
    and lower(coalesce(po.status,'')) not in ('received','completed','closed','cancelled','canceled');
  select coalesce(sum(pr.net_pay),0) into v_payroll from public.payroll_records pr where pr.business_id=p_business_id and pr.created_at>=now()-make_interval(days=>v_days);

  select count(*) filter (where e.exposure_type='customer'),count(*) filter (where e.exposure_type='lead'),
         coalesce(sum(e.numeric_value) filter (where e.exposure_type='revenue'),0),count(*) filter (where e.exposure_type='deal')
    into v_target_customer_count,v_target_lead_count,v_target_revenue,v_target_deal_count
    from public.business_market_exposures e where e.business_id=p_business_id and upper(e.country_code)=upper(p_target_country)
      and e.observed_at>=now()-make_interval(days=>v_days);

  select coalesce(jsonb_agg(jsonb_build_object('metric_key',m.metric_key,'value',m.numeric_value,'text_value',m.text_value,'unit',m.unit,
    'direction',m.direction,'source',m.source,'source_url',m.source_url,'source_date',m.source_date,'methodology',m.methodology,'confidence',m.confidence)
    order by m.source_date desc),'[]'::jsonb)
    into v_target_signals from public.country_market_metrics m where upper(m.country_code)=upper(p_target_country);

  v_evidence:=jsonb_build_array(
    jsonb_build_object('type','internal','metric','paid_revenue','value',v_revenue,'currency',v_currency,'period_days',v_days),
    jsonb_build_object('type','internal','metric','open_pipeline','value',v_pipeline,'currency',v_currency,'period_days',v_days),
    jsonb_build_object('type','internal','metric','won_deals','value',v_won_deals,'period_days',v_days),
    jsonb_build_object('type','internal','metric','closed_deals','value',v_total_closed,'period_days',v_days),
    jsonb_build_object('type','internal','metric','crm_contacts','value',v_customers,'period_days',v_days),
    jsonb_build_object('type','internal','metric','overdue_balance','value',v_overdue,'currency',v_currency),
    jsonb_build_object('type','internal','metric','inventory_gross_margin_value','value',v_inventory_value,'currency',v_currency),
    jsonb_build_object('type','internal','metric','active_staff','value',v_employee_count),
    jsonb_build_object('type','internal','metric','cash_income','value',v_cash_income,'currency',v_currency,'period_days',v_days),
    jsonb_build_object('type','internal','metric','cash_expense','value',v_cash_expense,'currency',v_currency,'period_days',v_days),
    jsonb_build_object('type','internal','metric','net_cash','value',v_net_cash,'currency',v_currency,'period_days',v_days),
    jsonb_build_object('type','internal','metric','active_projects','value',v_active_projects),
    jsonb_build_object('type','internal','metric','overdue_tasks','value',v_overdue_tasks),
    jsonb_build_object('type','internal','metric','open_purchase_orders','value',v_open_purchase_orders,'currency',v_currency),
    jsonb_build_object('type','internal','metric','payroll','value',v_payroll,'currency',v_currency,'period_days',v_days),
    jsonb_build_object('type','target_market','metric','known_customer_exposure','value',v_target_customer_count,'country',upper(p_target_country)),
    jsonb_build_object('type','target_market','metric','known_lead_exposure','value',v_target_lead_count,'country',upper(p_target_country)),
    jsonb_build_object('type','target_market','metric','known_revenue_exposure','value',v_target_revenue,'country',upper(p_target_country)),
    jsonb_build_object('type','target_market','metric','country_signal_count','value',jsonb_array_length(v_target_signals),'country',upper(p_target_country))
  );

  if v_target_customer_count=0 and v_target_lead_count=0 and v_target_revenue=0 then
    v_gaps:=v_gaps||jsonb_build_object('type','market_validation_gap','title','No recorded customer or demand evidence in the target country','detail','Avenize cannot treat the target market as validated until client, lead, deal or revenue evidence is recorded.','evidence_level','insufficient_data');
  end if;
  if jsonb_array_length(v_target_signals)=0 then
    v_gaps:=v_gaps||jsonb_build_object('type','external_data_gap','title','No source-backed country signals are loaded','detail','Country-level opportunity analysis needs verified external metrics with source, date and methodology.','evidence_level','insufficient_data');
  end if;
  if v_overdue>0 then
    v_gaps:=v_gaps||jsonb_build_object('type','internal_readiness_gap','title','Receivables require attention before expansion','detail','The current business has overdue receivables; this is an internal operating constraint, not a judgement about the target market.','value',v_overdue,'currency',v_currency,'evidence_level','fact');
  end if;
  if v_overdue_tasks>0 then
    v_gaps:=v_gaps||jsonb_build_object('type','execution_readiness_gap','title','Open work is already overdue','detail','Expansion analysis should account for unresolved delivery capacity and overdue work in the current business.','count',v_overdue_tasks,'evidence_level','fact');
  end if;
  if v_target_customer_count>0 then
    v_opportunities:=v_opportunities||jsonb_build_object('type','validated_market_signal','title','Existing customer evidence exists in the target country','detail','Use observed customer/revenue behaviour to investigate repeatability, segment fit and scalable acquisition.','customers',v_target_customer_count,'revenue',v_target_revenue,'evidence_level','fact');
  end if;
  if v_target_lead_count>v_target_customer_count and v_target_lead_count>0 then
    v_opportunities:=v_opportunities||jsonb_build_object('type','demand_to_conversion','title','Recorded demand exceeds recorded customer penetration','detail','The target market has more recorded lead exposure than customer exposure; investigate conversion, offer fit and sales coverage.','leads',v_target_lead_count,'customers',v_target_customer_count,'evidence_level','inference');
  end if;
  if v_net_cash>0 and v_overdue_tasks=0 then
    v_opportunities:=v_opportunities||jsonb_build_object('type','operating_capacity_signal','title','Current operating evidence does not show negative net cash or overdue tasks','detail','This is a descriptive readiness signal only; it is not a recommendation to expand.','net_cash',v_net_cash,'currency',v_currency,'evidence_level','fact');
  end if;

  return jsonb_build_object(
    'source_country',upper(v_source_country),'target_country',upper(p_target_country),'industry',v_industry,'currency',v_currency,'period_days',v_days,
    'internal_business_snapshot',jsonb_build_object(
      'paid_revenue',v_revenue,'open_pipeline',v_pipeline,'won_deals',v_won_deals,'closed_deals',v_total_closed,'crm_contacts',v_customers,
      'overdue_balance',v_overdue,'inventory_gross_margin_value',v_inventory_value,'active_staff',v_employee_count,
      'cash_income',v_cash_income,'cash_expense',v_cash_expense,'net_cash',v_net_cash,'active_projects',v_active_projects,
      'overdue_tasks',v_overdue_tasks,'open_purchase_orders',v_open_purchase_orders,'payroll',v_payroll
    ),
    'target_market_context',jsonb_build_object(
      'profile',(select to_jsonb(p) from public.country_market_profiles p where upper(p.country_code)=upper(p_target_country)),
      'signals',v_target_signals,
      'recorded_business_exposure',jsonb_build_object('customers',v_target_customer_count,'leads',v_target_lead_count,'revenue',v_target_revenue,'deals',v_target_deal_count)
    ),
    'gaps',v_gaps,'opportunities',v_opportunities,'evidence',v_evidence,
    'disclaimer','Analysis separates internal facts, external source-backed facts and inferences. Missing evidence is reported as a gap; Avenize does not invent market size, demand, returns or investment outcomes.'
  );
end;
$function$;


revoke all on function public.country_market_analysis(uuid,text,text,integer) from public, anon;
grant execute on function public.country_market_analysis(uuid,text,text,integer) to authenticated;
