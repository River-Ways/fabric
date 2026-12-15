import { beforeEach, describe, expect, it, vi } from 'vitest'
import { act, renderHook, waitFor } from '@testing-library/react'
import type { ReactNode } from 'react'
import { useTeamLimit } from '../../../src/lib/useEntitlement'
import { useAccessibleTools, useToolAccess } from '../../../src/lib/useToolAccess'
import {
  BusinessProvider,
  normalizeAccessibleBusinesses,
  resolveActiveBusinessId,
  useActiveBusinessId,
  useBusiness,
  type AccessibleBusiness,
} from '../../../src/lib/BusinessContext'

const mocks = vi.hoisted(() => ({
  staff: null as { user_id: string; business_id: string } | null,
  session: null as { user: { id: string } } | null,
  staffRole: 'owner' as string,
  rpc: vi.fn(),
  from: vi.fn(),
  filters: [] as Array<[string, string, string]>,
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: mocks.staff, session: mocks.session }),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { rpc: mocks.rpc, from: mocks.from },
}))

vi.mock('../../../src/lib/experienceContextCache', () => ({
  businessProfileCache: new Map(),
  clearExperienceContextCache: vi.fn(),
}))

vi.mock('../../../src/lib/auditLogger', () => ({
  auditLogger: { setBusinessContext: vi.fn() },
}))

vi.mock('../../../src/lib/ga4', () => ({
  trackEntitlementGranted: vi.fn(),
}))

const wrapper = ({ children }: { children: ReactNode }) => (
  <BusinessProvider>{children}</BusinessProvider>
)

function business(
  business_id: string,
  access_reason = 'direct_membership',
  access_role = 'staff',
): AccessibleBusiness {
  return {
    business_id,
    organization_id: 'org-1',
    access_role,
    access_reason,
  }
}

function deferred<T>() {
  let resolve!: (value: T) => void
  const promise = new Promise<T>((done) => { resolve = done })
  return { promise, resolve }
}

describe('BusinessContext access-set normalization', () => {
  it('deduplicates direct and organization-scope rows and prefers the direct role', () => {
    const rows = normalizeAccessibleBusinesses([
      business('business-b', 'organization_scope', 'group_admin'),
      business('business-a', 'direct_membership', 'owner'),
      business('business-b', 'direct_membership', 'manager'),
    ])

    expect(rows.map((row) => row.business_id)).toEqual(['business-a', 'business-b'])
    expect(rows[1].access_reason).toBe('direct_membership')
    expect(rows[1].access_role).toBe('manager')
  })

  it('resolves saved choice, then default, then deterministic accessible fallback', () => {
    const rows = [business('business-b'), business('business-a')]
    const normalized = normalizeAccessibleBusinesses(rows)

    expect(resolveActiveBusinessId(normalized, 'business-b', 'business-a')).toBe('business-b')
    expect(resolveActiveBusinessId(normalized, 'not-accessible', 'business-a')).toBe('business-a')
    expect(resolveActiveBusinessId(normalized, 'not-accessible', 'also-not-accessible')).toBe('business-a')
    expect(resolveActiveBusinessId([], 'not-accessible', 'also-not-accessible')).toBeNull()
  })
})

describe('useTeamLimit active-business scoping', () => {
  beforeEach(() => {
    mocks.staff = { user_id: 'user-a', business_id: 'home-business-a' }
    mocks.staffRole = 'owner'
    mocks.rpc.mockReset().mockResolvedValue({ data: [], error: null })
    mocks.from.mockReset()
    mocks.filters = []
    mocks.from.mockImplementation((table: string) => {
      if (table === 'businesses') {
        return { select: () => ({ in: async () => ({ data: [] }) }) }
      }
      if (table === 'business_entitlements') {
        return {
          select: () => ({
            eq: (column: string, value: string) => {
              mocks.filters.push([table, column, value])
              return { maybeSingle: async () => ({ data: { team_limit: 7 } }) }
            },
          }),
        }
      }
      if (table === 'staff') {
        return {
          select: () => {
            const filters: Record<string, string> = {}
            const query: any = {
              eq: (column: string, value: string) => {
                filters[column] = value
                mocks.filters.push([table, column, value])
                return query
              },
              or: (_filter: string) => query,
              then: (resolve: (value: any) => unknown, reject: (reason: unknown) => unknown) => {
                const result = filters.user_id
                  ? {
                      data: [{
                        id: 'staff-active-a',
                        user_id: filters.user_id,
                        business_id: filters.business_id,
                        role: mocks.staffRole,
                        active: true,
                        is_active: true,
                      }],
                      error: null,
                    }
                  : { count: 2 }
                return Promise.resolve(result).then(resolve, reject)
              },
            }
            return query
          },
        }
      }
      throw new Error(`Unexpected table lookup: ${table}`)
    })
  })

  it('uses the explicitly selected business instead of the home-business row', async () => {
    const { result } = renderHook(() => useTeamLimit('active-business-b'), { wrapper })
    await waitFor(() => expect(result.current.loading).toBe(false))

    expect(mocks.filters).toContainEqual(['business_entitlements', 'business_id', 'active-business-b'])
    expect(mocks.filters).toContainEqual(['staff', 'business_id', 'active-business-b'])
    expect(result.current.currentCount).toBe(2)
    expect(result.current.limit).toBe(7)
  })

  it('does not fall back to the home business while no workspace is verified', async () => {
    const { result } = renderHook(() => useTeamLimit(null), { wrapper })
    await waitFor(() => expect(result.current.loading).toBe(false))

    expect(mocks.from).not.toHaveBeenCalled()
    expect(result.current.currentCount).toBe(0)
  })
})

describe('BusinessContext account isolation', () => {
  beforeEach(() => {
    mocks.staff = null
    mocks.rpc.mockReset()
    mocks.from.mockReset()
    mocks.filters = []
    mocks.from.mockImplementation((table: string) => {
      if (table === 'businesses') {
        return { select: () => ({ in: async () => ({ data: [] }) }) }
      }
      if (table === 'business_entitlements') {
        return {
          select: () => ({
            eq: (column: string, value: string) => {
              mocks.filters.push([table, column, value])
              return { maybeSingle: async () => ({ data: { team_limit: 7 } }) }
            },
          }),
        }
      }
      if (table === 'staff') {
        return {
          select: () => {
            const filters: Record<string, string> = {}
            const query: any = {
              eq: (column: string, value: string) => {
                filters[column] = value
                mocks.filters.push([table, column, value])
                return query
              },
              or: (_filter: string) => query,
              then: (resolve: (value: any) => unknown, reject: (reason: unknown) => unknown) => {
                const result = filters.user_id
                  ? { data: [{ id: 'staff-active-a', user_id: filters.user_id, business_id: filters.business_id, role: mocks.staffRole, active: true, is_active: true }], error: null }
                  : { count: 2 }
                return Promise.resolve(result).then(resolve, reject)
              },
            }
            return query
          },
        }
      }
      throw new Error(`Unexpected table lookup: ${table}`)
    })
    window.localStorage.clear()
  })

  it('hides the previous account workspace immediately while the next membership resolves', async () => {
    const first = deferred<{ data: AccessibleBusiness[]; error: null }>()
    const second = deferred<{ data: AccessibleBusiness[]; error: null }>()
    mocks.rpc.mockReturnValueOnce(first.promise).mockReturnValueOnce(second.promise)

    mocks.staff = { user_id: 'user-a', business_id: 'business-a' }
    const { result, rerender } = renderHook(
      () => ({
        context: useBusiness(),
        activeBusinessId: useActiveBusinessId(mocks.staff as any),
      }),
      { wrapper },
    )

    expect(result.current.context.loading).toBe(true)
    expect(result.current.context.activeBusinessId).toBeNull()
    await act(async () => {
      first.resolve({ data: [business('business-a')], error: null })
    })
    await waitFor(() => expect(result.current.context.activeBusinessId).toBe('business-a'))

    act(() => {
      mocks.staff = { user_id: 'user-b', business_id: 'business-b' }
      rerender()
    })

    expect(result.current.context.accessibleBusinesses).toEqual([])
    expect(result.current.context.activeBusinessId).toBeNull()
    expect(result.current.activeBusinessId).toBeNull()
    expect(result.current.context.loading).toBe(true)

    await act(async () => {
      second.resolve({ data: [business('business-b')], error: null })
    })
    await waitFor(() => expect(result.current.context.activeBusinessId).toBe('business-b'))
    expect(result.current.context.accessibleBusinesses.map((row) => row.business_id)).toEqual(['business-b'])
  })

  it('fails closed on membership RPC errors instead of falling back to staff.business_id', async () => {
    mocks.staff = { user_id: 'user-a', business_id: 'business-a' }
    mocks.rpc.mockResolvedValueOnce({ data: null, error: new Error('membership lookup failed') })

    const { result } = renderHook(
      () => ({
        context: useBusiness(),
        activeBusinessId: useActiveBusinessId(mocks.staff as any),
      }),
      { wrapper },
    )

    await waitFor(() => expect(result.current.context.loading).toBe(false))
    expect(result.current.context.accessibleBusinesses).toEqual([])
    expect(result.current.context.activeBusinessId).toBeNull()
    expect(result.current.activeBusinessId).toBeNull()
    expect(result.current.context.error).toMatch(/could not be verified/i)
  })
})


describe('active-business tool entitlements', () => {
  beforeEach(() => {
    mocks.staff = { user_id: 'user-a', business_id: 'home-business-a' }
    mocks.staffRole = 'owner'
    mocks.rpc.mockReset().mockImplementation(async (name: string) => {
      if (name === 'get_current_accessible_businesses') {
        return { data: [business('active-business-a')], error: null }
      }
      if (name === 'get_current_membership') {
        return {
          data: [{
            id: 'staff-active-a',
            business_id: 'active-business-a',
            role: 'owner',
            is_active: true,
          }],
          error: null,
        }
      }
      return { data: [], error: null }
    })
    mocks.from.mockReset().mockImplementation((table: string) => {
      if (table === 'businesses') {
        return { select: () => ({ in: async () => ({ data: [] }) }) }
      }
      if (table === 'business_entitlements') {
        return {
          select: () => ({
            eq: () => ({
              maybeSingle: async () => ({ data: { features: { inventory: false } }, error: null }),
            }),
          }),
        }
      }
      if (table === 'staff') {
        return {
          select: () => {
            const filters: Record<string, string> = {}
            const query: any = {
              eq: (column: string, value: string) => {
                filters[column] = value
                return query
              },
              or: (_filter: string) => query,
              then: (resolve: (value: any) => unknown, reject: (reason: unknown) => unknown) =>
                Promise.resolve({
                  data: [{
                    id: 'staff-active-a',
                    user_id: filters.user_id,
                    business_id: filters.business_id,
                    role: mocks.staffRole,
                    active: true,
                    is_active: true,
                  }],
                  error: null,
                }).then(resolve, reject),
            }
            return query
          },
        }
      }
      if (table === 'staff_functional_roles') {
        return {
          select: () => ({
            eq: async () => ({
              data: [{
                functional_role_id: 'role-inventory',
                functional_roles: [{ functional_role_tools: [{ tool_key: 'inventory' }] }],
              }],
              error: null,
            }),
          }),
        }
      }
      throw new Error(`Unexpected table lookup: ${table}`)
    })
  })

  it('owner access bypasses functional-role filtering but never the plan entitlement', async () => {
    const { result } = renderHook(() => ({
      tools: useAccessibleTools(),
      inventory: useToolAccess('inventory'),
      crm: useToolAccess('crm'),
    }), { wrapper })

    await waitFor(() => {
      expect(result.current.tools.loading).toBe(false)
      expect(result.current.inventory.loading).toBe(false)
      expect(result.current.crm.loading).toBe(false)
    })

    expect(result.current.tools.tools).toContain('crm')
    expect(result.current.tools.tools).not.toContain('inventory')
    expect(result.current.inventory.hasAccess).toBe(false)
    expect(result.current.crm.hasAccess).toBe(true)
  })

  it('a non-privileged role cannot elevate a feature beyond the business plan', async () => {
    mocks.staffRole = 'manager'
    mocks.rpc.mockImplementation(async (name: string) => {
      if (name === 'get_current_accessible_businesses') {
        return { data: [business('active-business-a')], error: null }
      }
      if (name === 'get_current_membership') {
        return {
          data: [{
            id: 'staff-active-a',
            business_id: 'active-business-a',
            role: 'manager',
            is_active: true,
          }],
          error: null,
        }
      }
      return { data: [], error: null }
    })

    const { result } = renderHook(() => useToolAccess('inventory'), { wrapper })
    await waitFor(() => expect(result.current.loading).toBe(false))
    expect(result.current.hasAccess).toBe(false)
  })
})


describe('organization-scope workspace access boundary', () => {
  beforeEach(() => {
    mocks.staff = null
    mocks.session = { user: { id: 'group-only-user' } }
    window.localStorage.clear()
    mocks.rpc.mockReset().mockImplementation(async (name: string) => {
      if (name === 'get_current_accessible_businesses') {
        return {
          data: [business('group-only-subsidiary', 'organization_scope', 'group_admin')],
          error: null,
        }
      }
      if (name === 'get_current_membership') return { data: [], error: null }
      return { data: [], error: null }
    })
    mocks.from.mockReset().mockImplementation((table: string) => {
      if (table === 'businesses') {
        return { select: () => ({ in: async () => ({ data: [] }) }) }
      }
      throw new Error(`Unexpected table lookup: ${table}`)
    })
  })

  it('loads a group-only workspace from the authenticated session without granting CRM access', async () => {
    const { result } = renderHook(() => ({
      context: useBusiness(),
      crm: useToolAccess('crm'),
    }), { wrapper })

    await waitFor(() => {
      expect(result.current.context.loading).toBe(false)
      expect(result.current.crm.loading).toBe(false)
    })
    expect(result.current.context.activeBusinessId).toBe('group-only-subsidiary')
    expect(result.current.context.accessibleBusinesses[0]).toMatchObject({
      business_id: 'group-only-subsidiary',
      access_reason: 'organization_scope',
      access_role: 'group_admin',
    })
    expect(result.current.crm.hasAccess).toBe(false)
  })
})
