import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import {
  getSignatureDocumentPath,
  isValidSignatureImage,
  isValidSignatureToken,
  maskSignerEmail,
} from '../_shared/signature-public.ts'

const json = (body: unknown, status = 200, cors: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      ...cors,
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store, private',
      'Pragma': 'no-cache',
      'Vary': 'Origin',
    },
  })

async function fingerprintIp(ip: string): Promise<string> {
  const bytes = new TextEncoder().encode(`avenize:signature-public-ip-v1:${ip}`)
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))
  return Array.from(digest, byte => byte.toString(16).padStart(2, '0')).join('')
}

Deno.serve(async (req: Request) => {
  const cors = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, cors)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !serviceKey) return json({ error: 'Service unavailable' }, 503, cors)

  const parsed = await parseStrictJsonObject(req, 400_000)
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status, cors)
  const body = parsed.value
  const action = typeof body.action === 'string' ? body.action : ''
  const allowedFields = action === 'sign'
    ? ['action', 'token', 'signatureImage']
    : ['action', 'token']
  if (!['load', 'sign', 'decline'].includes(action) || rejectUnknownFields(body, allowedFields).length) {
    return json({ error: 'Invalid request' }, 400, cors)
  }

  const token = typeof body.token === 'string' ? body.token.trim() : ''
  if (!isValidSignatureToken(token)) return json({ error: 'Signing link is invalid or expired' }, 404, cors)

  const ip = req.headers.get('cf-connecting-ip')?.trim() || ''
  if (!ip || ip.length > 64 || ip.includes(',') || /\s/.test(ip)) {
    return json({ error: 'Request could not be verified' }, 503, cors)
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  })

  let fingerprint: string
  try {
    fingerprint = await fingerprintIp(ip)
  } catch {
    return json({ error: 'Request could not be verified' }, 503, cors)
  }

  const maxAttempts = action === 'load' ? 20 : action === 'sign' ? 5 : 5
  const { data: allowed, error: rateError } = await admin.rpc('check_edge_rate_limit', {
    p_identifier: `signature-public-ip-v1:${fingerprint}`,
    p_action: `signature_public_${action}`,
    p_max_attempts: maxAttempts,
    p_window_seconds: 60,
  })
  if (rateError || typeof allowed !== 'boolean') return json({ error: 'Security check unavailable' }, 503, cors)
  if (!allowed) return json({ error: 'Too many attempts. Try again shortly.' }, 429, { ...cors, 'Retry-After': '60' })

  const { data: signer, error: signerError } = await admin
    .from('signature_signers')
    .select('id,request_id,business_id,name,email,order_index,status,viewed_at,signed_at,signature_image_url')
    .eq('signing_token', token)
    .maybeSingle()
  if (signerError) return json({ error: 'Signing service unavailable' }, 503, cors)
  if (!signer) return json({ error: 'Signing link is invalid or expired' }, 404, cors)

  const { data: request, error: requestError } = await admin
    .from('signature_requests')
    .select('id,business_id,title,description,message,document_name,document_url,status,expires_at,created_at')
    .eq('id', signer.request_id)
    .maybeSingle()
  if (requestError) return json({ error: 'Signing service unavailable' }, 503, cors)
  if (!request || request.business_id !== signer.business_id) return json({ error: 'Signing link is invalid or expired' }, 404, cors)

  const expiry = request.expires_at ? new Date(request.expires_at).getTime() : 0
  if (!Number.isFinite(expiry) || expiry <= Date.now()
      || ['voided', 'expired', 'declined'].includes(request.status)
      || signer.status === 'declined') {
    return json({ error: 'This signing request has expired or is no longer available' }, 410, cors)
  }

  if (action === 'load') {
    if (!['pending', 'viewed', 'signed'].includes(signer.status)
        || !['pending', 'sent', 'viewed', 'partially_signed', 'signed'].includes(request.status)) {
      return json({ error: 'This signing link is no longer available' }, 410, cors)
    }

    if (signer.status === 'pending' && request.status !== 'signed') {
      const { error: viewedError } = await admin.rpc('mark_signature_viewed', { p_token: token })
      if (viewedError) return json({ error: 'Could not record document access' }, 503, cors)
      signer.status = 'viewed'
      signer.viewed_at = new Date().toISOString()
    }

    const path = getSignatureDocumentPath(request.document_url, request.business_id)
    if (!path) return json({ error: 'The document is unavailable' }, 404, cors)
    const { data: signed, error: signedError } = await admin.storage
      .from('documents')
      .createSignedUrl(path, Math.max(1, Math.min(1800, Math.floor((expiry - Date.now()) / 1000))))
    if (signedError || !signed?.signedUrl) return json({ error: 'The document is unavailable' }, 503, cors)

    const { data: otherSigners, error: otherSignersError } = await admin
      .from('signature_signers')
      .select('id,name,email,order_index,status,signed_at')
      .eq('request_id', request.id)
      .order('order_index')
    if (otherSignersError) return json({ error: 'Signing service unavailable' }, 503, cors)

    return json({
      signer: {
        id: signer.id,
        name: signer.name,
        email: signer.email,
        order_index: signer.order_index,
        status: signer.status,
        viewed_at: signer.viewed_at,
        signed_at: signer.signed_at,
      },
      request: {
        id: request.id,
        title: request.title,
        description: request.description,
        message: request.message,
        document_name: request.document_name,
        document_url: signed.signedUrl,
        status: request.status,
        expires_at: request.expires_at,
        created_at: request.created_at,
      },
      all_signers: (otherSigners || []).map(item => ({
        id: item.id,
        name: item.name,
        email: maskSignerEmail(item.email),
        order_index: item.order_index,
        status: item.status,
        signed_at: item.signed_at,
      })),
    }, 200, cors)
  }

  if (action === 'sign') {
    if (!['pending', 'viewed'].includes(signer.status)
        || !['pending', 'sent', 'viewed', 'partially_signed'].includes(request.status)) {
      return json({ error: 'This signing link is no longer available' }, 409, cors)
    }
    if (!isValidSignatureImage(body.signatureImage)) return json({ error: 'Signature image is invalid or too large' }, 400, cors)
    const userAgent = (req.headers.get('user-agent') || '').slice(0, 1024)
    const { data, error } = await admin.rpc('record_signature', {
      p_token: token,
      p_signature_image_url: body.signatureImage,
      p_ip_address: ip,
      p_user_agent: userAgent,
    })
    if (error) return json({ error: 'Could not record the signature' }, 503, cors)
    if (data?.error) return json({ error: 'This document may already be signed or is no longer available' }, 409, cors)
    return json(data, 200, cors)
  }

  if (!['pending', 'viewed'].includes(signer.status)
      || !['pending', 'viewed', 'partially_signed'].includes(request.status)) {
    return json({ error: 'This signing link is no longer available' }, 409, cors)
  }
  const { error: declineError } = await admin.rpc('decline_signature', { p_token: token })
  if (declineError) return json({ error: 'Could not decline the signing request' }, 503, cors)
  return json({ ok: true }, 200, cors)
})
