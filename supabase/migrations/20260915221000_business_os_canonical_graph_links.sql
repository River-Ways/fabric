create or replace function public.derive_canonical_graph_links()
returns trigger
language plpgsql
security definer
set search_path = public, extensions, auth, pg_temp
as $function$
declare
  r jsonb := to_jsonb(new);
  b uuid := nullif(r->>'business_id','')::uuid;
  sid uuid := nullif(r->>'id','')::uuid;
  target uuid;
begin
  if b is null or sid is null then return new; end if;
  if tg_table_name='lead_requests' then
    target:=nullif(r->>'lead_id','')::uuid; if target is not null then perform public.link_entities(b,'request',sid,'for_lead','lead',target,'canonical_fk'); end if;
  elsif tg_table_name='quotes' then
    target:=nullif(r->>'lead_id','')::uuid; if target is not null then perform public.link_entities(b,'quote',sid,'for_lead','lead',target,'canonical_fk'); end if;
    target:=nullif(r->>'request_id','')::uuid; if target is not null then perform public.link_entities(b,'quote',sid,'for_request','request',target,'canonical_fk'); end if;
    target:=nullif(r->>'deal_id','')::uuid; if target is not null then perform public.link_entities(b,'quote',sid,'for_deal','deal',target,'canonical_fk'); end if;
  elsif tg_table_name='sales_orders' then
    target:=nullif(r->>'quote_id','')::uuid; if target is not null then perform public.link_entities(b,'order',sid,'from_quote','quote',target,'canonical_fk'); end if;
    target:=nullif(r->>'request_id','')::uuid; if target is not null then perform public.link_entities(b,'order',sid,'from_request','request',target,'canonical_fk'); end if;
    target:=nullif(r->>'lead_id','')::uuid; if target is not null then perform public.link_entities(b,'order',sid,'from_lead','lead',target,'canonical_fk'); end if;
    target:=nullif(r->>'contact_id','')::uuid; if target is not null then perform public.link_entities(b,'order',sid,'for_customer','customer',target,'canonical_fk'); end if;
  elsif tg_table_name='purchase_orders' then
    target:=nullif(r->>'requisition_id','')::uuid; if target is not null then perform public.link_entities(b,'purchase_order',sid,'from_requisition','requisition',target,'canonical_fk'); end if;
    target:=nullif(r->>'vendor_id','')::uuid; if target is not null then perform public.link_entities(b,'purchase_order',sid,'for_vendor','vendor',target,'canonical_fk'); end if;
  elsif tg_table_name='goods_receipts' then
    target:=nullif(r->>'po_id','')::uuid; if target is not null then perform public.link_entities(b,'goods_receipt',sid,'for_purchase_order','purchase_order',target,'canonical_fk'); end if;
  elsif tg_table_name='payroll_records' then
    target:=nullif(r->>'staff_id','')::uuid; if target is not null then perform public.link_entities(b,'payroll_record',sid,'for_employee','staff',target,'canonical_fk'); end if;
  elsif tg_table_name='resource_allocations' then
    target:=nullif(r->>'project_id','')::uuid; if target is not null then perform public.link_entities(b,'resource_allocation',sid,'for_project','project',target,'canonical_fk'); end if;
    target:=nullif(r->>'staff_id','')::uuid; if target is not null then perform public.link_entities(b,'resource_allocation',sid,'for_employee','staff',target,'canonical_fk'); end if;
  elsif tg_table_name='tasks' then
    target:=nullif(r->>'assignee_id','')::uuid; if target is not null then perform public.link_entities(b,'task',sid,'assigned_to','staff',target,'canonical_fk'); end if;
  elsif tg_table_name='projects' then
    target:=nullif(r->>'owner_id','')::uuid; if target is not null then perform public.link_entities(b,'project',sid,'owned_by','staff',target,'canonical_fk'); end if;
  end if;
  return new;
exception when others then return new;
end;
$function$;

create trigger graph_canonical_lead_requests after insert or update on public.lead_requests for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_quotes after insert or update on public.quotes for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_sales_orders after insert or update on public.sales_orders for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_purchase_orders after insert or update on public.purchase_orders for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_goods_receipts after insert or update on public.goods_receipts for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_payroll_records after insert or update on public.payroll_records for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_resource_allocations after insert or update on public.resource_allocations for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_tasks after insert or update on public.tasks for each row execute function public.derive_canonical_graph_links();
create trigger graph_canonical_projects after insert or update on public.projects for each row execute function public.derive_canonical_graph_links();