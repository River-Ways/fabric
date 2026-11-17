import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } })

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !serviceKey) return json({ error: 'Signing document service unavailable' }, 503)

  const body = await req.json().catch(() => ({}))
  const token = typeof body?.token === 'string' ? body.token : ''
  if (token.length < 32 || token.length > 512) return json({ error: 'not_found' }, 404)

  const admin = createClient(url, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  })
  const { data: signer, error: signerError } = await admin
    .from('signature_signers')
    .select('id,request_id,status')
    .eq('signing_token', token)
    .maybeSingle()
  if (signerError || !signer) return json({ error: 'not_found' }, 404)

  const { data: request, error: requestError } = await admin
    .from('signature_requests')
    .select('id,business_id,document_id,document_url,status,expires_at')
    .eq('id', signer.request_id)
    .maybeSingle()
  if (requestError || !request) return json({ error: 'not_found' }, 404)
  if (request.expires_at && new Date(request.expires_at).getTime() <= Date.now()) return json({ error: 'expired' }, 404)
  if (['draft', 'expired', 'voided', 'declined'].includes(request.status) || signer.status === 'declined') {
    return json({ error: 'not_available' }, 404)
  }
  if (!request.document_id) return json({ error: 'document_not_registered' }, 409)

  const { data: document, error: documentError } = await admin
    .from('documents')
    .select('url,scan_status')
    .eq('id', request.document_id)
    .eq('business_id', request.business_id)
    .maybeSingle()
  if (documentError || !document || document.url !== request.document_url) {
    return json({ error: 'document_not_found' }, 404)
  }
  if (document.scan_status !== 'clean') {
    return json({ error: 'scan_pending', message: 'This document is not available until its security scan is clean.' }, 409)
  }

  const { data: signed, error: signedError } = await admin.storage
    .from('documents')
    .createSignedUrl(document.url, 3600)
  if (signedError || !signed?.signedUrl) return json({ error: 'document_unavailable' }, 503)

  return json({ signed_url: signed.signedUrl, expires_in: 3600 })
})
