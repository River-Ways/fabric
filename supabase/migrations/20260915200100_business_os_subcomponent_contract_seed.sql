-- Seed the first executable subcomponent contracts against canonical Avenize systems.
-- Only canonical tables/functions already present in the platform contract are referenced here.
DO $$
DECLARE
  component_row uuid;
  subcomponent_row uuid;
BEGIN
  -- Finance: Accounts Receivable
  SELECT id INTO component_row FROM public.business_os_capabilities WHERE component_key = 'ar' AND domain_key = 'finance';
  IF component_row IS NOT NULL THEN
    INSERT INTO public.business_os_subcomponents(component_id,subcomponent_key,name,description,canonical_tables,canonical_functions,canonical_route,transaction_chain,state_machine)
    VALUES (component_row,'invoicing','Customer Invoicing','Create, issue, revise and track customer invoices.','{invoices,invoice_items}','{refresh_business_metrics}','/app/finance','Invoice → Payment → Ledger','draft → issued → partially_paid → paid → overdue → void')
    ON CONFLICT(component_id,subcomponent_key) DO UPDATE SET description=EXCLUDED.description,canonical_tables=EXCLUDED.canonical_tables,canonical_functions=EXCLUDED.canonical_functions,updated_at=now()
    RETURNING id INTO subcomponent_row;
    INSERT INTO public.business_os_subcomponent_contracts(subcomponent_id,contract_key,contract_type,target,notes)
    VALUES (subcomponent_row,'invoice-table','table','public.invoices','Canonical customer invoice ledger entity')
    ON CONFLICT(subcomponent_id,contract_key) DO UPDATE SET target=EXCLUDED.target,updated_at=now();
  END IF;

  -- Sales: CRM
  SELECT id INTO component_row FROM public.business_os_capabilities WHERE component_key = 'crm' AND domain_key = 'sales';
  IF component_row IS NOT NULL THEN
    INSERT INTO public.business_os_subcomponents(component_id,subcomponent_key,name,description,canonical_tables,canonical_functions,canonical_route,transaction_chain,state_machine)
    VALUES (component_row,'lead-management','Lead Management','Capture, qualify, route and progress demand into opportunities.','{leads,lead_requests}','{create_lead_request}','/app/crm','Lead → Deal → Quote','new → qualified → converted → lost')
    ON CONFLICT(component_id,subcomponent_key) DO UPDATE SET description=EXCLUDED.description,canonical_tables=EXCLUDED.canonical_tables,canonical_functions=EXCLUDED.canonical_functions,updated_at=now()
    RETURNING id INTO subcomponent_row;
    INSERT INTO public.business_os_subcomponent_contracts(subcomponent_id,contract_key,contract_type,target,notes)
    VALUES
      (subcomponent_row,'leads-table','table','public.leads','Canonical lead record'),
      (subcomponent_row,'lead-request-function','function','create_lead_request','Canonical lead/request creation contract')
    ON CONFLICT(subcomponent_id,contract_key) DO UPDATE SET target=EXCLUDED.target,updated_at=now();
  END IF;

  -- Sales: Quote-to-Order
  SELECT id INTO component_row FROM public.business_os_capabilities WHERE component_key = 'quote' AND domain_key = 'sales';
  IF component_row IS NOT NULL THEN
    INSERT INTO public.business_os_subcomponents(component_id,subcomponent_key,name,description,canonical_tables,canonical_functions,canonical_route,transaction_chain,state_machine)
    VALUES (component_row,'quote-lifecycle','Quote Lifecycle','Draft, issue, present, accept or reject commercial quotes.','{quotes,lead_requests,sales_orders}','{create_quote,respond_to_quote,create_sales_order,transition_demand,get_quote_by_token}','/app/quotes','Lead → Deal → Quote → Order','draft → sent → accepted → rejected → expired → converted')
    ON CONFLICT(component_id,subcomponent_key) DO UPDATE SET description=EXCLUDED.description,canonical_tables=EXCLUDED.canonical_tables,canonical_functions=EXCLUDED.canonical_functions,updated_at=now()
    RETURNING id INTO subcomponent_row;
    INSERT INTO public.business_os_subcomponent_contracts(subcomponent_id,contract_key,contract_type,target,notes)
    VALUES
      (subcomponent_row,'quotes-table','table','public.quotes','Canonical quote record'),
      (subcomponent_row,'create-quote','function','create_quote','Canonical quote creation'),
      (subcomponent_row,'respond-quote','function','respond_to_quote','Canonical quote response'),
      (subcomponent_row,'sales-order','function','create_sales_order','Canonical accepted-quote to order transition')
    ON CONFLICT(subcomponent_id,contract_key) DO UPDATE SET target=EXCLUDED.target,updated_at=now();
  END IF;

  -- Procurement: Procure-to-Pay
  SELECT id INTO component_row FROM public.business_os_capabilities WHERE component_key = 'purchasing' AND domain_key = 'procurement';
  IF component_row IS NOT NULL THEN
    INSERT INTO public.business_os_subcomponents(component_id,subcomponent_key,name,description,canonical_tables,canonical_functions,canonical_route,transaction_chain,state_machine)
    VALUES (component_row,'purchase-lifecycle','Purchase Lifecycle','Requisition, approval, purchase order, receipt and settlement handoff.','{requisitions,purchase_requests,purchase_orders,purchase_order_items,goods_receipts,goods_receipt_lines}','{}','/app/procurement','Need → Requisition → Approval → Purchase Order → Receipt → Vendor Bill → Payment → Ledger','draft → submitted → approved → ordered → received → closed')
    ON CONFLICT(component_id,subcomponent_key) DO UPDATE SET description=EXCLUDED.description,canonical_tables=EXCLUDED.canonical_tables,updated_at=now()
    RETURNING id INTO subcomponent_row;
    INSERT INTO public.business_os_subcomponent_contracts(subcomponent_id,contract_key,contract_type,target,notes)
    VALUES
      (subcomponent_row,'requisitions-table','table','public.requisitions','Canonical requisition entity'),
      (subcomponent_row,'purchase-orders-table','table','public.purchase_orders','Canonical purchase order entity'),
      (subcomponent_row,'goods-receipts-table','table','public.goods_receipts','Canonical receiving entity')
    ON CONFLICT(subcomponent_id,contract_key) DO UPDATE SET target=EXCLUDED.target,updated_at=now();
  END IF;

  -- Inventory: stock
  SELECT id INTO component_row FROM public.business_os_capabilities WHERE component_key = 'stock' AND domain_key = 'inventory';
  IF component_row IS NOT NULL THEN
    INSERT INTO public.business_os_subcomponents(component_id,subcomponent_key,name,description,canonical_tables,canonical_functions,canonical_route,transaction_chain,state_machine)
    VALUES (component_row,'stock-control','Stock Control','Track stock by item/location, reservation, movement and fulfilment.','{inventory,stock_movements,avenize_inventory_ledger,avenize_stock_locations,avenize_stock_reservations}','{}','/app/inventory','Purchase/Order → Receipt/Reservation → Stock → Fulfilment','available → reserved → allocated → fulfilled → adjusted')
    ON CONFLICT(component_id,subcomponent_key) DO UPDATE SET description=EXCLUDED.description,canonical_tables=EXCLUDED.canonical_tables,updated_at=now()
    RETURNING id INTO subcomponent_row;
    INSERT INTO public.business_os_subcomponent_contracts(subcomponent_id,contract_key,contract_type,target,notes)
    VALUES
      (subcomponent_row,'inventory-table','table','public.inventory','Canonical inventory state'),
      (subcomponent_row,'stock-movements-table','table','public.stock_movements','Canonical stock movement history'),
      (subcomponent_row,'reservations-table','table','public.avenize_stock_reservations','Canonical reservation state')
    ON CONFLICT(subcomponent_id,contract_key) DO UPDATE SET target=EXCLUDED.target,updated_at=now();
  END IF;

  -- Automation: canonical event bus
  SELECT id INTO component_row FROM public.business_os_capabilities WHERE component_key = 'events' AND domain_key = 'automation';
  IF component_row IS NOT NULL THEN
    INSERT INTO public.business_os_subcomponents(component_id,subcomponent_key,name,description,canonical_tables,canonical_functions,canonical_events,canonical_route,transaction_chain,state_machine)
    VALUES (component_row,'event-dispatch','Event Dispatch','Emit, persist, subscribe and dispatch canonical business events.','{business_events,avenize_event_subscriptions,business_event_handlers}','{emit_business_event}','{DealWon,DealLost,InvoiceOverdue,TaskCompleted,ProjectDelayed,InventoryLow,CampaignConverted,EmployeeExited,CustomerInactive,ContractExpiring,PayrollDue}','/app/activity','Business Event → Handler → Outcome → Metric','pending → emitted → handled → completed/failed')
    ON CONFLICT(component_id,subcomponent_key) DO UPDATE SET description=EXCLUDED.description,canonical_tables=EXCLUDED.canonical_tables,canonical_functions=EXCLUDED.canonical_functions,updated_at=now()
    RETURNING id INTO subcomponent_row;
    INSERT INTO public.business_os_subcomponent_contracts(subcomponent_id,contract_key,contract_type,target,notes)
    VALUES
      (subcomponent_row,'event-bus','table','public.business_events','Canonical event bus'),
      (subcomponent_row,'event-emitter','function','emit_business_event','Canonical event emission function')
    ON CONFLICT(subcomponent_id,contract_key) DO UPDATE SET target=EXCLUDED.target,updated_at=now();
  END IF;
END $$;
