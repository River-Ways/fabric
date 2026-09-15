-- Correct journey event requirements after separating event contracts from event occurrences.
update public.business_os_journey_contracts
set required_events = case journey_key
  when 'lead-to-revenue' then array['DealWon']::text[]
  when 'procure-to-pay' then array[]::text[]
  when 'employee-to-payroll' then array['PayrollDue','EmployeeExited']::text[]
  when 'project-to-margin' then array['ProjectDelayed','TaskCompleted']::text[]
  when 'event-to-action' then array['DealWon','InvoiceOverdue','TaskCompleted','ProjectDelayed','InventoryLow','CampaignConverted','EmployeeExited','CustomerInactive','ContractExpiring','PayrollDue']::text[]
  when 'quote-portal-to-order' then array['DealWon']::text[]
  else required_events
end,
updated_at = now()
where journey_key in (
  'lead-to-revenue','procure-to-pay','employee-to-payroll',
  'project-to-margin','event-to-action','quote-portal-to-order'
);

comment on table public.business_os_journey_contracts is
  'Executable cross-module journey contracts. Event requirements reference canonical event contracts, not historical event occurrences.';
