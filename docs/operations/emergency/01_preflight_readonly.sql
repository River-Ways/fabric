-- 01_preflight_readonly.sql — READ-ONLY detection of the public-booking leak.
--
-- Safe to run against production. Contains no DDL and no DML: every statement
-- is a catalog read or a privilege query. Run as the restricted inspection role.
--
-- Interpretation: any non-empty result from A or B means the leak is LIVE in
-- this database and the emergency patch is required.

\echo '=== A. Anonymous table privileges on the booking surface (expect NONE) ==='
select c.relname as table_name, p.priv as privilege
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
cross join lateral (values ('SELECT'),('INSERT'),('UPDATE'),('DELETE'),('TRUNCATE'),('REFERENCES'),('TRIGGER')) as p(priv)
where n.nspname = 'public'
  and c.relname in ('businesses','services','appointments','clients','staff','user_xp')
  and has_table_privilege('anon', c.oid, p.priv)
order by c.relname, p.priv;

\echo '=== B. Cross-tenant public policies still present (expect NO ROWS) ==='
select c.relname as table_name, pol.polname as policy_name,
       pg_get_expr(pol.polqual, pol.polrelid) as using_expression
from pg_policy pol
join pg_class c on c.oid = pol.polrelid
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and pol.polname in ('services_business_select','appointments_public_select_by_ref')
order by c.relname, pol.polname;

\echo '=== C. Are the scoped replacement RPCs present? (expect 2 rows) ==='
select p.proname as rpc,
       pg_get_function_identity_arguments(p.oid) as signature,
       p.prosecdef as is_security_definer,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('get_public_booking_context','get_public_booking_availability')
order by p.proname;

\echo '=== C2. Availability overload count (must be exactly 1) ==='
-- A second overload of this name makes the frontend's three-argument call
-- ambiguous and breaks the public booking page for every visitor. A name-only
-- probe does not reveal this, so count the overloads explicitly. Any row other
-- than the single three-argument signature below must be retired before deploy.
select count(*) as overloads_present,
       count(*) filter (where pg_get_function_identity_arguments(p.oid)
         <> 'p_business_slug text, p_from timestamp with time zone, p_to timestamp with time zone') as stale_overloads,
       coalesce(string_agg(p.oid::regprocedure::text, ', ' order by p.oid::regprocedure::text), '(none)') as signatures
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'get_public_booking_availability';

\echo '=== D. Anonymous EXECUTE on the public booking write path (expect true) ==='
select p.proname as rpc, has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'book_appointment_by_slug';

\echo '=== E. Tenants that would be exposed if A or B is non-empty ==='
select count(distinct business_id) as businesses_with_appointments,
       count(*) as appointment_rows,
       count(*) filter (where notes is not null and notes <> '') as rows_with_notes
from public.appointments;
