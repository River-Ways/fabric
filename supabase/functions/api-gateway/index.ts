// api-gateway — public read-only API gateway.
// API keys are verified server-side and every resource is business-scoped.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const RESOURCES: Record<string, { table: string; select: string }> = {
  contacts: { table: 'contacts', select: 'id,name,email,phone,company,created_at' },
  deals: { table: 'deals', select: 'id,title,stage,value,contact_id,created_at' },
  invoices: { table: 'invoices', select: 'id,invoice_number,client_name,client_email,total_amount,status,due_date,created_at' },
  products: { table: 'products', select: 'id,name,sku,price,stock,category,created_at' },
  tasks: { table: 'tasks', select: 'id,title,status,priority,assignee_id,due_date,created_at' },
}

interface VerifiedKey { api_key_id: string; business_id: string; scopes: string[]; permissions: string[] }

const json = (body: unknown, status: number, req: Request) => new Response(JSON.stringify(body), {
  status,
  headers: { ...getCorsHeaders(req), 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
})

async function verifyKey(rawKey: string, ip: string | null): Promise<VerifiedKey | null> {
  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !serviceKey) return null
  const supabase = createClient(supabaseUrl, serviceKey)
  const { data, error } = await supabase.rpc('verify_api_key', { p_raw_key: rawKey, p_ip: ip })
  if (error || !data) return null
  const row = Array.isArray(data) ? data[0] : data
  if (!row?.business_id) return null
  return { api_key_id: row.api_key_id, business_id: row.business_id, scopes: Array.isArray(row.scopes) ? row.scopes : [], permissions: Array.isArray(row.permissions) ? row.permissions : [] }
}

Deno.serve(async (req) => {
  if (!isAllowedOrigin(req)) return json({ error: 'Origin not allowed' }, 403, req)
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: getCorsHeaders(req) })
  if (req.method !== 'GET') return json({ error: 'Method not allowed. The public API is read-only.' }, 405, req)

  const authHeader = req.headers.get('Authorization') || ''
  if (!authHeader.startsWith('Bearer ')) return json({ error: 'Unauthorized' }, 401, req)
  const rawKey = authHeader.substring(7).trim()
  if (!rawKey.startsWith('avenize_') || rawKey.length > 512) return json({ error: 'Unauthorized' }, 401, req)

  const ip = req.headers.get('X-Forwarded-For')?.split(',')[0]?.trim() || null
  const verified = await verifyKey(rawKey, ip)
  if (!verified) return json({ error: 'Invalid, expired, or inactive API key.' }, 401, req)
  if (!verified.scopes.includes('data:read')) return json({ error: 'API key lacks the data:read scope.' }, 403, req)

  const url = new URL(req.url)
  const pathParts = url.pathname.split('/').filter(Boolean)
  const gatewayIdx = pathParts.findIndex((p) => p === 'api-gateway')
  const resource = pathParts[gatewayIdx + 1]
  const cfg = resource ? RESOURCES[resource] : undefined
  if (!cfg) return json({ error: 'Unknown resource.' }, 404, req)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY') || Deno.env.get('VITE_SUPABASE_ANON_KEY')
  if (!supabaseUrl || !anonKey) return json({ error: 'Service unavailable' }, 503, req)
  const supabase = createClient(supabaseUrl, anonKey)
  const parsedLimit = Number.parseInt(url.searchParams.get('limit') || '50', 10)
  const limit = Number.isFinite(parsedLimit) ? Math.min(Math.max(parsedLimit, 1), 200) : 50
  const { data, error } = await supabase.from(cfg.table).select(cfg.select).eq('business_id', verified.business_id).order('created_at', { ascending: false }).limit(limit)
  if (error) {
    console.error('[api-gateway] resource lookup failed', error)
    return json({ error: 'Failed to fetch resource.' }, 500, req)
  }
  return json({ resource, count: data?.length || 0, data: data || [] }, 200, req)
})
