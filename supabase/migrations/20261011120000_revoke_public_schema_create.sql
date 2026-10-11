-- Prevent untrusted API roles from creating objects in public.
--
-- SECURITY DEFINER functions use public-qualified tables and many set a
-- public-first search_path. Supabase's current public schema ACL grants CREATE
-- to PUBLIC, so anon/authenticated inherit CREATE even though their direct ACL
-- entries only grant USAGE. A client able to create shadow objects can attack
-- privileged functions that resolve any object without an explicit schema.
-- Clients need schema USAGE and table/RPC grants, not schema CREATE.
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM anon, authenticated;

DO $verify$
BEGIN
  IF has_schema_privilege('anon', 'public', 'CREATE') THEN
    RAISE EXCEPTION 'anon still has CREATE on public schema';
  END IF;
  IF has_schema_privilege('authenticated', 'public', 'CREATE') THEN
    RAISE EXCEPTION 'authenticated still has CREATE on public schema';
  END IF;
  IF NOT has_schema_privilege('anon', 'public', 'USAGE') THEN
    RAISE EXCEPTION 'anon lost required USAGE on public schema';
  END IF;
  IF NOT has_schema_privilege('authenticated', 'public', 'USAGE') THEN
    RAISE EXCEPTION 'authenticated lost required USAGE on public schema';
  END IF;
END
$verify$;
