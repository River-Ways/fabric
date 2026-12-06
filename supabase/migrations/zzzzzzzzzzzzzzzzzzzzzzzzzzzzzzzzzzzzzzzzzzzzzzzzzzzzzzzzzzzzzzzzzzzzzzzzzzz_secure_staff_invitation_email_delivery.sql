-- Keep invitation-bearing email events out of the member-readable delivery
-- ledger. The preceding 70-z migration has already removed direct grants on
-- public.invites and replaced the legacy OR TRUE policy with authorised RPCs:
-- list_pending_invites, get_invite_join_url and queue_invite_email(business,email).
-- email-service resolves payload.invite_id to a still-valid token only inside
-- its service-role boundary immediately before rendering the message.

drop policy if exists email_events_member_read on public.email_events;
create policy email_events_member_read on public.email_events
  for select to authenticated
  using (
    template <> 'invite'
    and business_id in (select business_id from public.get_current_staff())
  );

comment on policy email_events_member_read on public.email_events is
  'Business members can read their own delivery ledger except invitation events; the email service resolves invite bearer links from invite IDs at send time.';

-- Repeat the explicit anon table-privilege closure in the final migration so
-- the static public-surface audit and database ACL state share one closeout point.
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.businesses FROM anon;
REVOKE UPDATE ON TABLE public.businesses FROM anon;
REVOKE DELETE ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE INSERT ON TABLE public.services FROM anon;
REVOKE UPDATE ON TABLE public.services FROM anon;
REVOKE DELETE ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;
REVOKE INSERT ON TABLE public.staff FROM anon;
REVOKE UPDATE ON TABLE public.staff FROM anon;
REVOKE DELETE ON TABLE public.staff FROM anon;
