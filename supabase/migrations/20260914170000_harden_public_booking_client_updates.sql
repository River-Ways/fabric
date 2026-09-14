-- Public booking already has a SECURITY DEFINER RPC that performs the
-- complete client/appointment write atomically and validates the business
-- slug. The legacy anon UPDATE policy from 076 was broader than that contract:
-- any caller who knew a client row id could attempt to modify that row as anon.
--
-- Remove the table-level UPDATE path. PublicAppointments uses
-- book_appointment_by_slug instead, so returning bookers remain supported
-- without exposing arbitrary client updates through PostgREST.

DROP POLICY IF EXISTS "clients_public_update" ON public.clients;

REVOKE UPDATE ON TABLE public.clients FROM anon;

SELECT 'public clients: anonymous arbitrary UPDATE path removed; booking writes remain RPC-only' AS status;
