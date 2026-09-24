-- Automate major business lifecycle events through the canonical business event bus.
create or replace function public.emit_business_lifecycle_event()
returns trigger language plpgsql security definer
set search_path=public,extensions,auth,storage,pg_temp
as $$
declare
  v_new jsonb:=to_jsonb(NEW); v_old jsonb:=case when TG_OP='UPDATE' then to_jsonb(OLD) else '{}'::jsonb end;
  v_business_id uuid:=nullif(v_new->>'business_id','')::uuid; v_entity_id uuid:=nullif(v_new->>'id','')::uuid;
  v_actor_id uuid; v_event_type text:=TG_ARGV[0]; v_status_field text:=coalesce(nullif(TG_ARGV[1],''),'status');
  v_target_status text:=nullif(TG_ARGV[2],''); v_previous_status text:=v_old->>v_status_field; v_current_status text:=v_new->>v_status_field;
begin
  if v_business_id is null or v_entity_id is null then return NEW; end if;
  if TG_OP='INSERT' and TG_ARGV[3]='update_only' then return NEW; end if;
  if TG_OP='UPDATE' and TG_ARGV[3]='insert_only' then return NEW; end if;
  if TG_OP='UPDATE' and v_target_status is not null and (v_current_status is null or lower(v_current_status)<>lower(v_target_status) or lower(coalesce(v_previous_status,''))=lower(v_target_status)) then return NEW; end if;
  if TG_OP='INSERT' and v_target_status is not null and (v_current_status is null or lower(v_current_status)<>lower(v_target_status)) then return NEW; end if;
  begin select g.id into v_actor_id from public.get_current_staff() g where g.business_id=v_business_id limit 1; exception when others then v_actor_id:=null; end;
  perform public.emit_business_event(v_business_id,v_event_type,TG_TABLE_NAME,v_entity_id,
    jsonb_build_object('operation',TG_OP,'table',TG_TABLE_NAME,'status_before',v_previous_status,'status_after',v_current_status,'record',v_new),
    jsonb_build_array(jsonb_build_object('entity_type',TG_TABLE_NAME,'entity_id',v_entity_id)),'system',v_actor_id,'form',null);
  return NEW;
exception when others then return NEW;
end;
$$;
revoke all on function public.emit_business_lifecycle_event() from public,anon,authenticated;

drop trigger if exists trg_business_event_lead_created on public.leads;
create trigger trg_business_event_lead_created after insert on public.leads for each row execute function public.emit_business_lifecycle_event('lead_created','','','insert_only');
drop trigger if exists trg_business_event_deal_created on public.deals;
create trigger trg_business_event_deal_created after insert on public.deals for each row execute function public.emit_business_lifecycle_event('deal_created','','','insert_only');
drop trigger if exists trg_business_event_invoice_created on public.invoices;
create trigger trg_business_event_invoice_created after insert on public.invoices for each row execute function public.emit_business_lifecycle_event('invoice_created','','','insert_only');
drop trigger if exists trg_business_event_expense_created on public.expense_claims;
create trigger trg_business_event_expense_created after insert on public.expense_claims for each row execute function public.emit_business_lifecycle_event('expense_created','','','insert_only');
drop trigger if exists trg_business_event_project_created on public.projects;
create trigger trg_business_event_project_created after insert on public.projects for each row execute function public.emit_business_lifecycle_event('project_created','','','insert_only');
drop trigger if exists trg_business_event_task_created on public.tasks;
create trigger trg_business_event_task_created after insert on public.tasks for each row execute function public.emit_business_lifecycle_event('task_created','','','insert_only');
drop trigger if exists trg_business_event_purchase_created on public.purchase_orders;
create trigger trg_business_event_purchase_created after insert on public.purchase_orders for each row execute function public.emit_business_lifecycle_event('purchase_created','','','insert_only');
drop trigger if exists trg_business_event_supplier_created on public.avenize_suppliers;
create trigger trg_business_event_supplier_created after insert on public.avenize_suppliers for each row execute function public.emit_business_lifecycle_event('supplier_created','','','insert_only');
drop trigger if exists trg_business_event_subscription_started on public.business_subscriptions;
create trigger trg_business_event_subscription_started after insert on public.business_subscriptions for each row execute function public.emit_business_lifecycle_event('subscription_started','status','active');

drop trigger if exists trg_business_event_invoice_sent on public.invoices;
create trigger trg_business_event_invoice_sent after update of status on public.invoices for each row execute function public.emit_business_lifecycle_event('invoice_sent','status','sent');
drop trigger if exists trg_business_event_payment_failed on public.payments;
create trigger trg_business_event_payment_failed after insert or update of status on public.payments for each row execute function public.emit_business_lifecycle_event('payment_failed','status','failed');
drop trigger if exists trg_business_event_expense_approved on public.expense_claims;
create trigger trg_business_event_expense_approved after update of status on public.expense_claims for each row execute function public.emit_business_lifecycle_event('expense_approved','status','approved');
drop trigger if exists trg_business_event_expense_rejected on public.expense_claims;
create trigger trg_business_event_expense_rejected after update of status on public.expense_claims for each row execute function public.emit_business_lifecycle_event('expense_rejected','status','rejected');
drop trigger if exists trg_business_event_project_completed on public.projects;
create trigger trg_business_event_project_completed after update of status on public.projects for each row execute function public.emit_business_lifecycle_event('project_completed','status','completed');
drop trigger if exists trg_business_event_task_overdue on public.tasks;
create trigger trg_business_event_task_overdue after update of status on public.tasks for each row execute function public.emit_business_lifecycle_event('task_overdue','status','overdue');
drop trigger if exists trg_business_event_purchase_approved on public.purchase_orders;
create trigger trg_business_event_purchase_approved after update of status on public.purchase_orders for each row execute function public.emit_business_lifecycle_event('purchase_approved','status','approved');
drop trigger if exists trg_business_event_subscription_cancelled on public.business_subscriptions;
create trigger trg_business_event_subscription_cancelled after update of status on public.business_subscriptions for each row execute function public.emit_business_lifecycle_event('subscription_cancelled','status','cancelled');

insert into public.business_event_handlers(event_type,handler_fn,run_order,is_active)
select v.event_type,'handler_global_business_event',100,true from (values
('lead_created'),('deal_created'),('invoice_created'),('invoice_sent'),('payment_failed'),
('expense_created'),('expense_approved'),('expense_rejected'),('project_created'),
('project_completed'),('task_created'),('task_overdue'),('purchase_created'),
('purchase_approved'),('supplier_created'),('subscription_started'),('subscription_cancelled')
) v(event_type)
where not exists (select 1 from public.business_event_handlers h where h.event_type=v.event_type and h.handler_fn='handler_global_business_event');