import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

type MetaPage = {
  id: string
  name: string
  access_token: string
  instagram_business_account?: { id: string; username?: string }
}
type MetaResponse<T> = T & { error?: { message?: string; code?: number } }

const json = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

function decodeBase64Url(value: string): Uint8Array {
  const normalized = value.replace(/-/g, '+').replace(/_/g, '/')
  const padded = normalized + '='.repeat((4 - normalized.length % 4) % 4)
  return Uint8Array.from(atob(padded), (character) => character.charCodeAt(0))
}

function base64Url(bytes: Uint8Array): string {
  let binary = ''
  for (const byte of bytes) binary += String.fromCharCode(byte)
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '')
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, '0')).join('')
}

async function encryptToken(plaintext: string): Promise<string> {
  const keyBytes = decodeBase64Url(Deno.env.get('SOCIAL_TOKEN_ENCRYPTION_KEY') || '')
  if (keyBytes.byteLength !== 32) throw new Error('Social token encryption key must decode to 32 bytes')
  const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'AES-GCM' }, false, ['encrypt'])
  const iv = crypto.getRandomValues(new Uint8Array(12))
  const ciphertext = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, key, new TextEncoder().encode(plaintext))
  return `v1.${base64Url(iv)}.${base64Url(new Uint8Array(ciphertext))}`
}

async function fetchJson<T>(url: URL): Promise<T> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), 20000)
  try {
    const response = await fetch(url, { signal: controller.signal })
    const body = await response.json().catch(() => ({})) as MetaResponse<T>
    if (!response.ok || body.error) throw new Error('Meta authorization failed. Review app permissions and try again.')
    return body
  } finally {
    clearTimeout(timer)
  }
}

serve(async (req) => {
  const cors = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const appId = Deno.env.get('META_APP_ID')
  const appSecret = Deno.env.get('META_APP_SECRET')
  const graphVersion = Deno.env.get('META_GRAPH_API_VERSION') || ''
  const redirectUri = Deno.env.get('SOCIAL_META_REDIRECT_URI')
  if (!url || !serviceKey || !appId || !appSecret || !redirectUri || !/^v\d+\.\d+$/.test(graphVersion)) {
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
  if (rejectUnknownFields(parsed.value, ['code', 'state']).length) return json({ error: 'Unknown request fields' }, 400, cors)
  const code = typeof parsed.value.code === 'string' ? parsed.value.code.trim() : ''
  const state = typeof parsed.value.state === 'string' ? parsed.value.state.trim() : ''
  if (!code || code.length > 4096 || !/^[A-Za-z0-9_-]{32,256}$/.test(state)) {
    return json({ error: 'OAuth callback parameters are invalid' }, 400, cors)
  }

  const stateHash = await sha256(state)
  const { data: consumedStates, error: stateError } = await admin.rpc('social_consume_oauth_state', {
    p_state_hash: stateHash,
  })
  const savedState = (consumedStates as Array<{ user_id: string; business_id: string }> | null)?.[0]
  if (stateError || !savedState) return json({ error: 'OAuth state expired or already used. Start the connection again.' }, 409, cors)
  if (savedState.user_id !== authData.user.id) return json({ error: 'OAuth session does not match the signed-in user' }, 403, cors)
  const { data: currentStaff, error: membershipError } = await admin.from('staff')
    .select('business_id,is_active,active,role')
    .eq('user_id', authData.user.id)
    .eq('business_id', savedState.business_id)
    .maybeSingle()
  if (membershipError) return json({ error: 'Unable to revalidate business membership' }, 500, cors)
  if (!currentStaff || currentStaff.is_active === false || currentStaff.active === false || !['owner', 'admin'].includes(currentStaff.role)) {
    return json({ error: 'Business owner/admin access is required to complete this connection' }, 403, cors)
  }

  try {
    const exchangeUrl = new URL(`https://graph.facebook.com/${graphVersion}/oauth/access_token`)
    exchangeUrl.searchParams.set('client_id', appId)
    exchangeUrl.searchParams.set('client_secret', appSecret)
    exchangeUrl.searchParams.set('redirect_uri', redirectUri)
    exchangeUrl.searchParams.set('code', code)
    const shortLived = await fetchJson<{ access_token: string }>(exchangeUrl)
    if (!shortLived.access_token) return json({ error: 'Meta did not return an access token' }, 502, cors)

    const longLivedUrl = new URL(`https://graph.facebook.com/${graphVersion}/oauth/access_token`)
    longLivedUrl.searchParams.set('grant_type', 'fb_exchange_token')
    longLivedUrl.searchParams.set('client_id', appId)
    longLivedUrl.searchParams.set('client_secret', appSecret)
    longLivedUrl.searchParams.set('fb_exchange_token', shortLived.access_token)
    const longLived = await fetchJson<{ access_token: string; expires_in?: number }>(longLivedUrl)

    const pagesUrl = new URL(`https://graph.facebook.com/${graphVersion}/me/accounts`)
    pagesUrl.searchParams.set('fields', 'id,name,access_token,instagram_business_account{id,username}')
    pagesUrl.searchParams.set('access_token', longLived.access_token)
    const pagesResult = await fetchJson<{ data?: MetaPage[] }>(pagesUrl)
    const page = pagesResult.data?.find((candidate) => candidate.id && candidate.access_token)
    if (!page) return json({ error: 'No Facebook Page was returned. Give the app access to a Page and try again.' }, 409, cors)

    const encryptedPageToken = await encryptToken(page.access_token)
    const now = new Date().toISOString()
    const { data: facebookIntegration, error: facebookError } = await admin.from('social_integrations')
      .upsert({
        business_id: savedState.business_id,
        platform: 'facebook',
        account_id: page.id,
        account_name: page.name,
        account_username: null,
        connected: true,
        connected_at: now,
        disconnected_at: null,
        metadata: { connection_method: 'meta_oauth', page_id: page.id, page_name: page.name },
      }, { onConflict: 'business_id,platform' })
      .select('id')
      .single()
    if (facebookError || !facebookIntegration) throw new Error('Unable to save the Facebook Page connection')

    const { error: facebookSecretError } = await admin.rpc('social_store_integration_secret', {
      p_integration_id: facebookIntegration.id,
      p_access_token_ciphertext: encryptedPageToken,
      p_refresh_token_ciphertext: null,
      p_token_expires_at: null,
    })
    if (facebookSecretError) throw new Error('Unable to secure the Facebook Page credential')

    let instagramConnected = false
    if (page.instagram_business_account?.id) {
      const { data: instagramIntegration, error: instagramError } = await admin.from('social_integrations')
        .upsert({
          business_id: savedState.business_id,
          platform: 'instagram',
          account_id: page.instagram_business_account.id,
          account_name: page.instagram_business_account.username || page.name,
          account_username: page.instagram_business_account.username || null,
          connected: true,
          connected_at: now,
          disconnected_at: null,
          metadata: { connection_method: 'meta_oauth', page_id: page.id, page_name: page.name },
        }, { onConflict: 'business_id,platform' })
        .select('id')
        .single()
      if (instagramError || !instagramIntegration) throw new Error('Unable to save the Instagram account connection')

      const { error: instagramSecretError } = await admin.rpc('social_store_integration_secret', {
        p_integration_id: instagramIntegration.id,
        p_access_token_ciphertext: encryptedPageToken,
        p_refresh_token_ciphertext: null,
        p_token_expires_at: null,
      })
      if (instagramSecretError) throw new Error('Unable to secure the Instagram credential')
      instagramConnected = true
    }

    return json({
      connected: true,
      facebook: page.name,
      instagram: instagramConnected ? (page.instagram_business_account?.username || 'connected') : null,
      note: 'The first Facebook Page returned by Meta was connected. Instagram is connected only when that Page has a linked professional account.',
    }, 200, cors)
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : 'Meta connection failed' }, 502, cors)
  }
})
