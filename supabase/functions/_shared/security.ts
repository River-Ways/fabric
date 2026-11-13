// SECURE SHARED SECURITY UTILITIES FOR EDGE FUNCTIONS

import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

export interface AuthUser {
  id: string
  email: string
  role: string
  business_id?: string
}

export interface BusinessMembership {
  id: string
  business_id: string
  role: string
}

/**
 * Resolve one unambiguous active membership for an authenticated identity.
 * Multi-business callers must supply the selected business ID; duplicate
 * actor rows in a business fail closed instead of choosing an arbitrary row.
 */
export async function resolveBusinessMembership(
  client: any,
  userId: string,
  requestedBusinessId?: string | null,
): Promise<BusinessMembership | null> {
  if (!userId) return null
  if (requestedBusinessId && !sanitizeUUID(requestedBusinessId)) return null

  let query = client.from('staff')
    .select('id, business_id, role')
    .eq('user_id', userId)
    .eq('is_active', true)
    .eq('active', true)

  if (requestedBusinessId) query = query.eq('business_id', requestedBusinessId)
  const { data, error } = await query.limit(2)
  if (error || !Array.isArray(data) || data.length !== 1) return null

  const membership = data[0]
  if (!membership?.id || !membership?.business_id || !membership?.role) return null
  return membership as BusinessMembership
}

export async function verifyAuth(req: Request): Promise<AuthUser | null> {
  const authHeader = req.headers.get('Authorization')
  if (!authHeader || !authHeader.startsWith('Bearer ')) return null
  const token = authHeader.substring(7)
  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    const supabase = createClient(supabaseUrl, supabaseServiceKey)
    const { data: { user }, error } = await supabase.auth.getUser(token)
    if (error || !user) return null
    const { data: memberships, error: membershipError } = await supabase.from('staff')
      .select('role, business_id')
      .eq('user_id', user.id)
      .eq('is_active', true)
      .eq('active', true)
      .limit(2)
    const staff = !membershipError && memberships?.length === 1 ? memberships[0] : null
    return { id: user.id, email: user.email || '', role: staff?.role || 'staff', business_id: staff?.business_id }
  } catch { return null }
}

export async function requireAuth(req: Request): Promise<AuthUser> {
  const user = await verifyAuth(req)
  if (!user) throw new Response(JSON.stringify({ error: 'Unauthorized' }), { status: 401, headers: { 'Content-Type': 'application/json' } })
  return user
}

export async function requireRole(req: Request, roles: string[]): Promise<AuthUser> {
  const user = await requireAuth(req)
  if (!roles.includes(user.role) && user.role !== 'owner') throw new Response(JSON.stringify({ error: 'Forbidden' }), { status: 403, headers: { 'Content-Type': 'application/json' } })
  return user
}

export function sanitizeString(input: string, maxLength: number = 1000): string {
  if (typeof input !== 'string') return ''
  return input.trim().slice(0, maxLength).replace(/[<>]/g, '').replace(/[\x00-\x1F\x7F]/g, '')
}

export function sanitizeEmail(email: string): string {
  const sanitized = sanitizeString(email, 254)
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
  return emailRegex.test(sanitized) ? sanitized : ''
}

export function sanitizeUUID(id: string): string | null {
  const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  return uuidRegex.test(id) ? id : null
}

const rateLimitStore = new Map<string, { count: number; resetTime: number }>()
export function checkRateLimit(identifier: string, maxRequests: number = 100, windowMs: number = 60000): { allowed: boolean; remaining: number; resetIn: number } {
  const now = Date.now()
  const record = rateLimitStore.get(identifier)
  if (!record || now > record.resetTime) {
    rateLimitStore.set(identifier, { count: 1, resetTime: now + windowMs })
    return { allowed: true, remaining: maxRequests - 1, resetIn: windowMs }
  }
  if (record.count >= maxRequests) return { allowed: false, remaining: 0, resetIn: record.resetTime - now }
  record.count++
  return { allowed: true, remaining: maxRequests - record.count, resetIn: record.resetTime - now }
}

const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
  'https://avenize.riverwayse.com',
  'https://www.avenize.riverwayse.com',
])

export function getCorsHeaders(requestOrigin?: string | null): Record<string, string> {
  const origin = requestOrigin && ALLOWED_ORIGINS.has(requestOrigin) ? requestOrigin : 'https://app.avenize.com'
  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
    'Vary': 'Origin',
  }
}