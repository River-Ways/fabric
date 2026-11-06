import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

class PublishOutcomeUnknown extends Error {}

class PublishRejected extends Error {}

type IntegrationSecret = {
  integration_id: string
  business_id: string
  platform: string
  account_id: string
  access_token_ciphertext: string
  refresh_token_ciphertext: string | null
  token_expires_at: string | null
}

const json = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

function decodeBase64Url(value: string): Uint8Array {
  const normalized = value.replace(/-/g, '+').replace(/_/g, '/')
  const padded = normalized + '='.repeat((4 - normalized.length % 4) % 4)
  return Uint8Array.from(atob(padded), (character) => character.charCodeAt(0))
}

async function decryptToken(envelope: string): Promise<string> {
  const keyValue = Deno.env.get('SOCIAL_TOKEN_ENCRYPTION_KEY') || ''
  const keyBytes = decodeBase64Url(keyValue)
  if (keyBytes.byteLength !== 32) throw new Error('Social token encryption key must decode to 32 bytes')

  const parts = envelope.split('.')
  if (parts.length !== 3 || parts[0] !== 'v1') throw new Error('Unsupported social token ciphertext format')
  const iv = decodeBase64Url(parts[1])
  const ciphertext = decodeBase64Url(parts[2])
  if (iv.byteLength !== 12 || ciphertext.byteLength < 17) throw new Error('Invalid social token ciphertext')

  const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'AES-GCM' }, false, ['decrypt'])
  const plaintext = await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, key, ciphertext)
  return new TextDecoder().decode(plaintext)
}

async function fetchWithTimeout(url: string, init: RequestInit, timeoutMs = 25000): Promise<Response> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  try {
    return await fetch(url, { ...init, signal: controller.signal })
  } finally {
    clearTimeout(timer)
  }
}

function constantTimeEqual(left: string, right: string): boolean {
  if (!left || left.length !== right.length) return false
  let difference = 0
  for (let index = 0; index < left.length; index++) difference |= left.charCodeAt(index) ^ right.charCodeAt(index)
  return difference === 0
}

async function graphRequest(path: string, fields: Record<string, string>, accessToken: string, version: string) {
  const endpoint = new URL(`https://graph.facebook.com/${version}/${path}`)
  const body = new URLSearchParams({ ...fields, access_token: accessToken })
  let response: Response
  try {
    response = await fetchWithTimeout(endpoint.toString(), {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body,
    })
  } catch {
    throw new PublishOutcomeUnknown('Provider response was not received. Reconcile the account before retrying.')
  }
  const result = await response.json().catch(() => ({})) as {
    id?: string
    error?: { code?: number; message?: string; type?: string }
  }
  if (response.status >= 500 || (response.ok && !result.id)) {
    throw new PublishOutcomeUnknown('Meta returned an ambiguous result. Reconcile the account before retrying.')
  }
  if (!response.ok || result.error) throw new PublishRejected('Meta rejected the publish request')
  if (!result.id) throw new PublishOutcomeUnknown('Meta returned no post identifier. Reconcile before retrying.')
  return result.id
}

serve(async (req) => {
  const corsHeaders = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, corsHeaders)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !serviceKey) return json({ error: 'Server configuration incomplete' }, 500, corsHeaders)

  const authorization = req.headers.get('Authorization') || ''
  const token = authorization.replace(/^Bearer\\s+/i, '')
  const expectedCronSecret = Deno.env.get('SOCIAL_PUBLISH_CRON_SECRET') || ''
  const suppliedCronSecret = req.headers.get('x-social-cron-secret') || ''
  const isCronRequest = expectedCronSecret.length >= 32 && constantTimeEqual(suppliedCronSecret, expectedCronSecret)
  if (!isCronRequest && !token) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const admin = createClient(url, serviceKey)
  let callerBusinessId: string | null = null
  if (!isCronRequest) {
    const { data: authData, error: authError } = await admin.auth.getUser(token)
    if (authError || !authData.user) return json({ error: 'Unauthorized' }, 401, corsHeaders)

    const { data: staff, error: staffError } = await admin.from('staff')
      .select('id,business_id,is_active,active,role')
      .eq('user_id', authData.user.id)
      .limit(1)
      .maybeSingle()
    if (staffError) return json({ error: 'Unable to resolve business membership' }, 500, corsHeaders)
    if (!staff || staff.is_active === false || staff.active === false) return json({ error: 'Active business membership required' }, 403, corsHeaders)
    if (!['owner', 'admin', 'manager'].includes(staff.role)) return json({ error: 'Only an owner, admin, or manager can publish social posts' }, 403, corsHeaders)
    callerBusinessId = staff.business_id
  }

  const parsed = await parseStrictJsonObject(req)
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status, corsHeaders)
  if (rejectUnknownFields(parsed.value, ['postId']).length) return json({ error: 'Unknown request fields' }, 400, corsHeaders)
  const postId = typeof parsed.value.postId === 'string' ? parsed.value.postId.trim() : ''
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(postId)) {
    return json({ error: 'postId is invalid' }, 400, corsHeaders)
  }

  let postQuery = admin.from('social_posts')
    .select('id,business_id,platform,content,image_url,status,scheduled_at,attempt_count')
    .eq('id', postId)
  if (callerBusinessId) postQuery = postQuery.eq('business_id', callerBusinessId)
  const { data: post, error: postError } = await postQuery.maybeSingle()
  if (postError) return json({ error: 'Failed to load post' }, 500, corsHeaders)
  if (!post) return json({ error: 'Post not found' }, 404, corsHeaders)
  const businessId = post.business_id

  // This first adapter release intentionally supports Meta only. Other platforms
  // must remain drafts until their own reviewed OAuth and publishing adapters ship.
  if (!['facebook', 'instagram'].includes(post.platform)) {
    return json({ error: `${post.platform} publishing is not enabled yet; your post remains unchanged` }, 501, corsHeaders)
  }
  if (isCronRequest) {
    if (post.status !== 'scheduled' || !post.scheduled_at || new Date(post.scheduled_at).getTime() > Date.now()) {
      return json({ error: 'Scheduled post is not due for publishing' }, 409, corsHeaders)
    }
  } else if (post.status !== 'draft' && post.status !== 'failed') {
    return json({ error: `Post cannot be published from ${post.status} status` }, 409, corsHeaders)
  }

  const { data: integration, error: integrationError } = await admin.from('social_integrations')
    .select('id,account_id,connected')
    .eq('business_id', businessId)
    .eq('platform', post.platform)
    .eq('connected', true)
    .maybeSingle()
  if (integrationError) return json({ error: 'Failed to load social connection' }, 500, corsHeaders)
  if (!integration?.account_id) return json({ error: `Connect a ${post.platform} account before publishing` }, 409, corsHeaders)

  const graphVersion = Deno.env.get('META_GRAPH_API_VERSION') || ''
  if (!/^v\d+\.\d+$/.test(graphVersion)) {
    return json({ error: 'Meta publishing is not configured: set META_GRAPH_API_VERSION' }, 503, corsHeaders)
  }

  const { data: secretRows, error: secretError } = await admin.rpc('social_get_integration_secret', {
    p_integration_id: integration.id,
  })
  const secret = (secretRows as IntegrationSecret[] | null)?.[0]
  if (secretError || !secret?.access_token_ciphertext || secret.business_id !== businessId) {
    return json({ error: 'The connected account has no usable server-side credential. Reconnect it after OAuth setup is complete.' }, 409, corsHeaders)
  }
  if (secret.token_expires_at && new Date(secret.token_expires_at).getTime() <= Date.now() + 120000) {
    return json({ error: 'The social account token is expired or expiring. Reconnect the account before publishing.' }, 409, corsHeaders)
  }

  // Atomically claim the post. A second click/request cannot send it again.
  const { data: claimed, error: claimError } = await admin.from('social_posts')
    .update({ status: 'publishing', publish_error: null, attempt_count: (post.attempt_count || 0) + 1 })
    .eq('id', post.id)
    .eq('business_id', businessId)
    .in('status', isCronRequest ? ['scheduled'] : ['draft', 'failed'])
    .select('id')
    .maybeSingle()
  if (claimError) return json({ error: 'Unable to claim post for publishing' }, 500, corsHeaders)
  if (!claimed) return json({ error: 'Post is already being published or is no longer eligible' }, 409, corsHeaders)

  let externalPostId: string
  try {
    const accessToken = await decryptToken(secret.access_token_ciphertext)
    if (!accessToken) throw new Error('Empty social access token')

    if (post.platform === 'facebook') {
      const fields: Record<string, string> = post.image_url
        ? { url: post.image_url, caption: post.content }
        : { message: post.content }
      const endpoint = post.image_url ? `${integration.account_id}/photos` : `${integration.account_id}/feed`
      externalPostId = await graphRequest(endpoint, fields, accessToken, graphVersion)
    } else {
      if (!post.image_url) throw new Error('Instagram feed publishing requires a publicly reachable image URL')
      const imageUrl = new URL(post.image_url)
      if (imageUrl.protocol !== 'https:') throw new Error('Instagram image URL must use HTTPS')
      const creationId = await graphRequest(`${integration.account_id}/media`, {
        image_url: imageUrl.toString(),
        caption: post.content,
      }, accessToken, graphVersion)
      externalPostId = await graphRequest(`${integration.account_id}/media_publish`, {
        creation_id: creationId,
      }, accessToken, graphVersion)
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Provider publish failed'
    const needsReconciliation = error instanceof PublishOutcomeUnknown
    const safeMessage = message.slice(0, 240)
    await admin.from('social_posts').update({
      status: needsReconciliation ? 'review_required' : 'failed',
      publish_error: safeMessage,
    }).eq('id', post.id).eq('business_id', businessId).eq('status', 'publishing')
    return json({ error: safeMessage, status: needsReconciliation ? 'review_required' : 'failed' }, needsReconciliation ? 202 : 502, corsHeaders)
  }

  const { error: finishError } = await admin.from('social_posts').update({
    status: 'published',
    published_at: new Date().toISOString(),
    external_post_id: externalPostId,
    publish_error: null,
  }).eq('id', post.id).eq('business_id', businessId).eq('status', 'publishing')
  if (finishError) {
    // The provider may have accepted the post. Do not retry automatically here:
    // quarantine the record so a human reconciles it before another send.
    await admin.from('social_posts').update({
      status: 'review_required',
      publish_error: 'Provider accepted the post but Avenize could not record the result. Reconcile before retrying.',
    }).eq('id', post.id).eq('business_id', businessId).eq('status', 'publishing')
    return json({ error: 'Provider accepted the post but Avenize could not record the result. Reconcile before retrying.', status: 'review_required', externalPostId }, 202, corsHeaders)
  }

  return json({ status: 'published', externalPostId }, 200, corsHeaders)
})
