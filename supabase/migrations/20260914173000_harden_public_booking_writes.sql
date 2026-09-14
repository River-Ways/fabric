-- The canonical public booking RPC is now the only anonymous booking write path.
-- The legacy table policies allowed callers to fabricate appointments and
-- client rows by supplying arbitrary tenant ids, staff ids, times and notes.
-- RLS on the appointment insert only checked that the service belonged to the
-- supplied business; it did not prove that the booking was created through the
-- public booking contract.

DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;

REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;

NOTIFY pgrst, 'reload schema';
