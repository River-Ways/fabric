-- Close the public portal invitation expiry gap.
-- The bearer token remains the only credential; an expired pending invitation
-- must not be transitioned to accepted.

create or replace function public.accept_portal_invitation(p_token text)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $portal$
declare
  v_invitation_id uuid;
begin
  if p_token is null or length(p_token) < 32 then
    return null;
  end if;

  update public.portal_invitations
     set status = 'accepted',
         accepted_at = now()
   where token = p_token
     and status = 'pending'
     and expires_at > now()
  returning id into v_invitation_id;

  return v_invitation_id;
end;
$portal$;

revoke all on function public.accept_portal_invitation(text) from public;
grant execute on function public.accept_portal_invitation(text) to anon, authenticated;
