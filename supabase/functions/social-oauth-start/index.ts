import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const json = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

function base64Url(bytes: Uint8Array): string {
  let binary = ''
  for (const byte of bytes) binary += String.fromCharCode(byte)
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '')
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, '0')).join('')
}

serve(async (req) => {
  const cors = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const appId = Deno.env.get('META_APP_ID')
  const graphVersion = Deno.env.get('META_GRAPH_API_VERSION') || ''
  const redirectUri = Deno.env.get('SOCIAL_META_REDIRECT_URI')
  if (!url || !serviceKey || !appId || !redirectUri || !/^v\d+\.\d+$/.test(graphVersion)) {
    return json({ error: 'Meta OAuth is not configured on the server' }, 503, cors)
  }

  const authorization = req.headers.get('Authorization') || ''
  const token = authorization.replace(/^Bearer\s+/i, '')
  if (!token) return json({ error: 'Unauthorized' }, 401, cors)

  const admin = createClient(url, serviceKey)
  const { data: authData, error: authError } = await admin.auth.getUser(token)
  if (authError || !authData.user) return json({ error: 'Unauthorized' }, 401, cors)

  const parsed = await parseStrictJsonObject(req)
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status, cors)
  if (rejectUnknownFields(parsed.value, []).length) return json({ error: 'Unknown request fields' }, 400, cors)

  const { data: staff, error: staffError } = await admin.from('staff')
    .select('id,business_id,is_active,active,role')
    .eq('user_id', authData.user.id)
    .limit(1)
    .maybeSingle()
  if (staffError) return json({ error: 'Unable to resolve business membership' }, 500, cors)
  if (!staff || staff.is_active === false || staff.active === false) return json({ error: 'Active business membership required' }, 403, cors)
  if (!['owner', 'admin'].includes(staff.role)) return json({ error: 'Only a business owner or admin can connect social accounts' }, 403, cors)

  const stateBytes = crypto.getRandomValues(new Uint8Array(32))
  const state = base64Url(stateBytes)
  const stateHash = await sha256(state)
  const { error: stateError } = await admin.rpc('social_create_oauth_state', {
    p_state_hash: stateHash,
    p_user_id: authData.user.id,
    p_business_id: staff.business_id,
    p_expires_at: new Date(Date.now() + 10 * 60 * 1000).toISOString(),
  })
  if (stateError) return json({ error: 'Unable to start a secure Meta connection. Apply the social OAuth migration first.' }, 503, cors)

  const authorizationUrl = new URL(`https://www.facebook.com/${graphVersion}/dialog/oauth`)
  authorizationUrl.searchParams.set('client_id', appId)
  authorizationUrl.searchParams.set('redirect_uri', redirectUri)
  authorizationUrl.searchParams.set('response_type', 'code')
  authorizationUrl.searchParams.set('state', state)
  authorizationUrl.searchParams.set('scope', [
    'pages_show_list',
    'pages_read_engagement',
    'pages_manage_posts',
    'instagram_basic',
    'instagram_content_publish',
  ].join(','))

  return json({ authorizationUrl: authorizationUrl.toString(), expiresInSeconds: 600 }, 200, cors)
})
