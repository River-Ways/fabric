-- Enforce tenant RLS even for table owners on the client-critical workflow chain.
alter table public.lead_requests force row level security;
alter table public.meeting_captures force row level security;
alter table public.meetings force row level security;
alter table public.quotes force row level security;
alter table public.sales_orders force row level security;
