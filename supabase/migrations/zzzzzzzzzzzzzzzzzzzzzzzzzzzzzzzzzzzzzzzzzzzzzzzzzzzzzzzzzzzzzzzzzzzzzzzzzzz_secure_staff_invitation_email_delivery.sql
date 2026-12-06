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
