import { useAuth } from '../lib/AuthContext'
import { hasPermission, type Module, type Permission, type Role } from '../lib/permissions'

const CORE_ROLES: Role[] = ['owner', 'admin', 'manager', 'team_lead', 'staff']

/**
 * Route-level core-role permission gate.
 * Module entitlement/readiness is enforced separately by RequireModule.
 * This is a UI boundary only; database RLS and server-side mutation checks
 * remain the authoritative protection for sensitive data and writes.
 */
export default function RequirePermission({
  module,
  permission,
  children,
}: {
  module: Module
  permission: Permission
  children: React.ReactNode
}) {
  const { staff, membership, loading } = useAuth()

  if (loading || membership === 'loading') return null
  if (membership !== 'member' || !staff || staff.active === false) return null

  const role = staff.role as Role
  const allowed = CORE_ROLES.includes(role) && hasPermission(role, module, permission)

  if (allowed) return <>{children}</>

  return (
    <section
      role="alert"
      aria-labelledby="permission-required-title"
      className="mx-auto mt-16 max-w-lg rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-center"
    >
      <h1 id="permission-required-title" className="text-lg font-semibold text-[var(--av-text)]">
        You don't have permission to open this area
      </h1>
      <p className="mt-2 text-sm text-[var(--av-text-secondary)]">
        This workspace restricts this setting to members with the required role.
        Ask a workspace owner or administrator to review your access.
      </p>
    </section>
  )
}
