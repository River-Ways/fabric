/**
 * Public signing portal broker.
 *
 * The signing page is intentionally unauthenticated, but document/signature
 * objects remain private. The signing token is the authorization credential;
 * the service role is never exposed to the browser. Returned object URLs are
 * short-lived signed URLs only.
 */
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
}
const SIGNED_URL_TTL_SECONDS = 300
const MAX_UPLOAD_BYTES = 2 * 1024 * 1024
const ALLOWED_TYPES = new Set(['image/png', 'image/jpeg', 'image/webp'])

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })

function getClients() {
  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !key) throw new Error('Signing portal unavailable')
  return createClient(url, key)
}

function storagePathFromUrl(value: string, bucket: string): string | null {
  try {
    const url = new URL(value)
    const marker = `/storage/v1/object/`
    const index = url.pathname.indexOf(marker)
    if (index < 0) return null
    const suffix = url.pathname.slice(index + marker.length)
    const prefixes = [`public/${bucket}/`, `sign/${bucket}/`, `${bucket}/`]
    for (const prefix of prefixes) {
      if (suffix.startsWith(prefix)) return decodeURIComponent(suffix.slice(prefix.length))
    }
    return null
  } catch {
    return null
  }
}

async function loadRequest(admin: ReturnType<typeof getClients>, token: string) {
  const { data, error } = await admin.rpc('get_signature_request_by_token', { p_token: token })
  if (error || !data || data.error === 'not_found') return null
  return data
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: corsHeaders })
  if (!['GET', 'POST'].includes(req.method)) return json({ error: 'GET or POST only' }, 405)

  try {
    const admin = getClients()
    const url = new URL(req.url)
    const token = url.searchParams.get('token')?.trim() || ''
    if (!token || token.length > 256) return json({ error: 'Invalid signing token' }, 400)

    const requestData = await loadRequest(admin, token)
    if (!requestData) return json({ error: 'Signing request not found' }, 404)

    const request = requestData.request
    const signer = requestData.signer
    if (!request || !signer) return json({ error: 'Signing request unavailable' }, 404)
    if (request.status === 'expired' || request.status === 'voided') return json({ error: 'Signing request expired' }, 410)
    if (request.expires_at && new Date(request.expires_at).getTime() < Date.now()) return json({ error: 'Signing request expired' }, 410)

    if (req.method === 'GET') {
      const path = storagePathFromUrl(String(request.document_url || ''), 'documents')
      if (!path) return json({ error: 'Document is not stored in a supported private bucket' }, 409)
      const { data: signed, error } = await admin.storage.from('documents').createSignedUrl(path, SIGNED_URL_TTL_SECONDS)
      if (error || !signed?.signedUrl) return json({ error: 'Could not authorize document access' }, 502)
      return json({ document_url: signed.signedUrl, expires_in: SIGNED_URL_TTL_SECONDS })
    }

    const contentType = req.headers.get('content-type') || ''
    if (!contentType.toLowerCase().startsWith('multipart/form-data')) return json({ error: 'multipart/form-data required' }, 415)
    const body = await req.arrayBuffer()
    if (body.byteLength > MAX_UPLOAD_BYTES) return json({ error: 'Signature image too large' }, 413)
    const type = contentType.match(/boundary=([^;]+)/i)?.[1]
    if (!type) return json({ error: 'Invalid multipart request' }, 400)

    // This endpoint accepts a raw image body. The browser must send the MIME
    // type as Content-Type; server-side allowlist and size checks are applied.
    if (!ALLOWED_TYPES.has(contentType.split(';')[0].trim().toLowerCase())) return json({ error: 'Unsupported signature image type' }, 415)

    const ext = contentType.toLowerCase().includes('jpeg') ? 'jpg' : contentType.toLowerCase().includes('webp') ? 'webp' : 'png'
    const path = `signatures/${signer.id}-${crypto.randomUUID()}.${ext}`
    const { error: uploadError } = await admin.storage.from('signatures').upload(path, body, {
      contentType: contentType.split(';')[0].trim().toLowerCase(),
      cacheControl: '300',
      upsert: false,
    })
    if (uploadError) return json({ error: 'Could not store signature image' }, 502)

    const { data: signed, error: signError } = await admin.storage.from('signatures').createSignedUrl(path, SIGNED_URL_TTL_SECONDS)
    if (signError || !signed?.signedUrl) return json({ error: 'Could not authorize stored signature' }, 502)
    return json({ path, signed_url: signed.signedUrl, expires_in: SIGNED_URL_TTL_SECONDS })
  } catch (error) {
    console.error('signature-portal error', error)
    return json({ error: 'Signing portal unavailable' }, 500)
  }
})
