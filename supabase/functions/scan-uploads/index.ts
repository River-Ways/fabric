import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

type ScanJob = {
  domain: 'capture_attachment' | 'meeting_media' | 'meeting_capture' | 'receipt'
  record_id: string
  bucket_id: string
  storage_path: string
  mime_type: string | null
  size_bytes: number | null
}

type ScannerReply = {
  verdict?: 'clean' | 'infected'
  sha256?: string
  scanner_version?: string
}

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
})

function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let mismatch = 0
  for (let i = 0; i < a.length; i++) mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i)
  return mismatch === 0
}

function hex(bytes: ArrayBuffer): string {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('')
}

function safeScannerUrl(raw: string): string | null {
  try {
    const url = new URL(raw)
    if (url.protocol !== 'https:' || url.username || url.password || url.hash) return null
    return url.toString()
  } catch {
    return null
  }
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const triggerSecret = Deno.env.get('SCAN_UPLOADS_TRIGGER_SECRET') || ''
  const suppliedSecret = req.headers.get('x-avenize-scan-secret') || ''
  if (!triggerSecret || !suppliedSecret || !constantTimeEqual(triggerSecret, suppliedSecret)) {
    return json({ error: 'Unauthorized' }, 401)
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const scannerUrlRaw = Deno.env.get('CLAMAV_SCANNER_URL')
  const scannerToken = Deno.env.get('CLAMAV_SCANNER_TOKEN')
  if (!supabaseUrl || !serviceKey || !scannerUrlRaw || !scannerToken) {
    return json({ error: 'Malware scanner is not configured; uploads remain quarantined' }, 503)
  }

  const scannerUrl = safeScannerUrl(scannerUrlRaw)
  if (!scannerUrl) return json({ error: 'Scanner endpoint must be a valid HTTPS URL' }, 503)

  const maxBytes = Math.max(1, Number(Deno.env.get('CLAMAV_MAX_FILE_BYTES') || 209715200))
  if (!Number.isSafeInteger(maxBytes)) return json({ error: 'CLAMAV_MAX_FILE_BYTES is invalid' }, 503)

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  })

  const { data: jobs, error: claimError } = await admin.rpc('claim_pending_upload_scans', { p_limit: 25 })
  if (claimError) {
    console.error('[scan-uploads] claim failed:', claimError.code || 'database_error')
    return json({ error: 'Could not claim upload scan jobs' }, 500)
  }

  const counts = { claimed: (jobs || []).length, clean: 0, infected: 0, errors: 0 }
  for (const job of (jobs || []) as ScanJob[]) {
    let verdict: 'clean' | 'infected' | 'error' = 'error'
    let digest: string | null = null
    let scannerVersion = 'clamav-service-unavailable'
    let errorCode = 'scanner_unavailable'

    try {
      const { data: file, error: downloadError } = await admin.storage
        .from(job.bucket_id)
        .download(job.storage_path)
      if (downloadError || !file) throw new Error('storage_download_failed')
      if (file.size <= 0 || file.size > maxBytes) throw new Error('file_size_outside_scanner_limit')

      const bytes = await file.arrayBuffer()
      digest = hex(await crypto.subtle.digest('SHA-256', bytes))

      const response = await fetch(scannerUrl, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${scannerToken}`,
          'Content-Type': 'application/octet-stream',
          'X-Content-SHA256': digest,
          'X-Upload-Domain': job.domain,
        },
        body: bytes,
        signal: AbortSignal.timeout(120000),
      })
      if (!response.ok) throw new Error('scanner_http_error')

      const result = await response.json().catch(() => null) as ScannerReply | null
      if (!result || !['clean', 'infected'].includes(String(result.verdict))) {
        throw new Error('scanner_invalid_response')
      }
      if (typeof result.sha256 !== 'string' || result.sha256.toLowerCase() !== digest) {
        throw new Error('scanner_digest_mismatch')
      }
      if (typeof result.scanner_version !== 'string' || !result.scanner_version.trim()) {
        throw new Error('scanner_version_missing')
      }

      verdict = result.verdict as 'clean' | 'infected'
      scannerVersion = result.scanner_version.slice(0, 120)
      errorCode = ''
    } catch (error) {
      const message = error instanceof Error ? error.message : 'scanner_error'
      errorCode = /^[a-z0-9_]{1,80}$/i.test(message) ? message : 'scanner_error'
    }

    const { data: applied, error: verdictError } = await admin.rpc('complete_upload_malware_scan', {
      p_domain: job.domain,
      p_record_id: job.record_id,
      p_sha256: digest,
      p_verdict: verdict,
      p_scanner_version: scannerVersion,
      p_error: verdict === 'error' ? errorCode : null,
    })
    if (verdictError || applied !== true) {
      counts.errors++
      console.error('[scan-uploads] verdict write failed:', verdictError?.code || 'record_not_updated')
      continue
    }
    if (verdict === 'clean') counts.clean++
    else if (verdict === 'infected') counts.infected++
    else counts.errors++
  }

  return json({ ok: true, ...counts })
})
