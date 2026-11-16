\\set ON_ERROR_STOP on\n\n-- Read-only PostgreSQL catalog evidence for SECURITY DEFINER RPC exposure.
-- Run ONLY against an isolated/rehearsal database (PostgreSQL 15 and 17).
-- This file performs SELECTs only; it does not change grants, roles, or data.
-- Effective EXECUTE, schema USAGE, and database CONNECT are reported separately.
-- The combined callable-path indicator requires all three. has_function_privilege
-- and has_database_privilege account for privileges inherited by the checked role.
-- Review owner, PUBLIC ACLs, role membership, schema ACLs, and default ACLs
-- together before proposing any privilege remediation.

\echo '=== SECURITY DEFINER functions/procedures: effective role access ==='
WITH target_roles AS (
  SELECT rolname, rolinherit
  FROM pg_roles
  WHERE rolname IN ('anon', 'authenticated', 'service_role')
)
SELECT
  n.nspname AS schema_name,
  p.proname AS routine_name,
  p.prokind AS routine_kind,
  pg_get_function_identity_arguments(p.oid) AS identity_arguments,
  pg_get_userbyid(p.proowner) AS owner_name,
  p.prosecdef AS security_definer,
  r.rolname AS checked_role,
  r.rolinherit AS role_inherit_enabled,
  has_function_privilege(r.rolname, p.oid, 'EXECUTE') AS effective_execute,
  has_schema_privilege(r.rolname, n.oid, 'USAGE') AS effective_schema_usage,
  has_database_privilege(r.rolname, current_database(), 'CONNECT') AS effective_database_connect,
  (
    has_function_privilege(r.rolname, p.oid, 'EXECUTE')
    AND has_schema_privilege(r.rolname, n.oid, 'USAGE')
    AND has_database_privilege(r.rolname, current_database(), 'CONNECT')
  ) AS effective_callable_path,
  COALESCE(array_to_string(p.proconfig, ', '), '') AS routine_settings
FROM pg_proc AS p
JOIN pg_namespace AS n ON n.oid = p.pronamespace
CROSS JOIN target_roles AS r
WHERE p.prosecdef
  AND p.prokind IN ('f', 'p')
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
ORDER BY n.nspname, p.proname, identity_arguments, r.rolname;

\echo '=== SECURITY DEFINER direct ACL entries (including PUBLIC) ==='
SELECT
  n.nspname AS schema_name,
  p.proname AS routine_name,
  p.prokind AS routine_kind,
  pg_get_function_identity_arguments(p.oid) AS identity_arguments,
  pg_get_userbyid(p.proowner) AS owner_name,
  CASE WHEN acl.grantee = 0 THEN 'PUBLIC'
       ELSE pg_get_userbyid(acl.grantee) END AS grantee,
  pg_get_userbyid(acl.grantor) AS grantor,
  acl.privilege_type,
  acl.is_grantable
FROM pg_proc AS p
JOIN pg_namespace AS n ON n.oid = p.pronamespace
CROSS JOIN LATERAL aclexplode(
  COALESCE(p.proacl, acldefault('f', p.proowner))
) AS acl
WHERE p.prosecdef
  AND p.prokind IN ('f', 'p')
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
ORDER BY n.nspname, p.proname, identity_arguments, grantee;

\echo '=== Schema USAGE ACL entries ==='
SELECT
  n.nspname AS schema_name,
  CASE WHEN acl.grantee = 0 THEN 'PUBLIC'
       ELSE pg_get_userbyid(acl.grantee) END AS grantee,
  pg_get_userbyid(acl.grantor) AS grantor,
  acl.privilege_type,
  acl.is_grantable
FROM pg_namespace AS n
CROSS JOIN LATERAL aclexplode(
  COALESCE(n.nspacl, acldefault('n', n.nspowner))
) AS acl
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND acl.privilege_type = 'USAGE'
ORDER BY n.nspname, grantee;

\echo '=== Direct role-membership edges touching the application roles (not transitive closure) ==='
-- This is a diagnostic edge listing only. It intentionally does not claim to
-- compute transitive membership closure across PostgreSQL 15/17 semantics.
-- The effective has_function_privilege/has_schema_privilege checks above are
-- the authoritative role-effective results for each named application role.
SELECT
  parent.rolname AS granted_role,
  member.rolname AS member_role,
  grantor.rolname AS grantor_role,
  m.admin_option,
  parent.rolinherit AS granted_role_inherit_flag,
  member.rolinherit AS member_role_inherit_flag
FROM pg_auth_members AS m
JOIN pg_roles AS parent ON parent.oid = m.roleid
JOIN pg_roles AS member ON member.oid = m.member
JOIN pg_roles AS grantor ON grantor.oid = m.grantor
WHERE parent.rolname IN ('anon', 'authenticated', 'service_role')
   OR member.rolname IN ('anon', 'authenticated', 'service_role')
ORDER BY parent.rolname, member.rolname;

\echo '=== Default privileges for future routines (not current-object effective ACLs) ==='
SELECT
  COALESCE(n.nspname, '<all schemas>') AS schema_scope,
  pg_get_userbyid(d.defaclrole) AS creator_role,
  CASE WHEN acl.grantee = 0 THEN 'PUBLIC'
       ELSE pg_get_userbyid(acl.grantee) END AS grantee,
  pg_get_userbyid(acl.grantor) AS grantor,
  acl.privilege_type,
  acl.is_grantable
FROM pg_default_acl AS d
LEFT JOIN pg_namespace AS n ON n.oid = d.defaclnamespace
CROSS JOIN LATERAL aclexplode(d.defaclacl) AS acl
WHERE d.defaclobjtype = 'f'
ORDER BY creator_role, schema_scope, grantee;
