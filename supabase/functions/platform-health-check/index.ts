// Supabase Edge Function: Platform Health Checker
// Secret-gated endpoint for scheduled platform health checks.
import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { hasValidSecretHeader } from '../_shared/request-secret.ts'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-cron-secret',
}

interface CheckResult {
  status: 'healthy' | 'degraded' | 'down' | 'unknown'
  error: string | null
  latencyMs: number | null
}

async function ping(url: string, timeoutMs = 8000) {
  const start = Date.now()
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  try {
    const res = await fetch(url, { signal: controller.signal })
    return { ok: res.ok, status: res.status, latencyMs: Date.now() - start, error: null as string | null }
  } catch (e) {
    return { ok: false, status: 0, latencyMs: Date.now() - start, error: e instanceof Error ? e.message : String(e) }
  } finally {
    clearTimeout(timer)
  }
}

async function checkSupabase(supabaseUrl: string): Promise<CheckResult> {
  const r = await ping(`${supabaseUrl}/health/v1`)
  if (r.ok || r.status === 404) return { status: 'healthy', error: null, latencyMs: r.latencyMs }
  if (r.status >= 500) return { status: 'degraded', error: `HTTP ${r.status}`, latencyMs: r.latencyMs }
  return { status: 'down', error: r.error || `HTTP ${r.status}`, latencyMs: r.latencyMs }
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (req.method !== 'GET' && req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'method_not_allowed' }), { status: 405, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
  }

  const cronSecret = Deno.env.get('PLATFORM_HEALTH_CRON_SECRET')
  // Never accept a privileged secret in the URL: URLs may be logged by proxies,
  // monitoring systems and browser history. The shared header check fails closed.
  if (!hasValidSecretHeader(req.headers, 'x-cron-secret', cronSecret)) {
    return new Response(JSON.stringify({ error: 'unauthorized' }), { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !serviceKey) {
    return new Response(JSON.stringify({ error: 'missing_supabase_env' }), { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
  }

  const supabase = createClient(supabaseUrl, serviceKey)
  const supa = await checkSupabase(supabaseUrl)
  const { error } = await supabase.rpc('record_integration_check', {
    p_integration: 'supabase',
    p_status: supa.status,
    p_error: supa.error,
    p_latency_ms: supa.latencyMs,
  })
  await Promise.resolve(supabase.rpc('evaluate_platform_alerts')).catch(() => {})

  // Evaluate thresholds first, then dispatch newly opened critical incidents.
  // The internal call uses the service-role JWT plus the same cron secret;
  // the pager independently validates the secret before sending notifications.
  const pagerSecret = Deno.env.get('PLATFORM_HEALTH_CRON_SECRET')
  if (pagerSecret) {
    try {
      const pagerResponse = await fetch(`${supabaseUrl}/functions/v1/platform-pager`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${serviceKey}`,
          apikey: serviceKey,
          'Content-Type': 'application/json',
          'x-cron-secret': pagerSecret,
        },
        body: JSON.stringify({ source: 'platform-health-check' }),
        signal: AbortSignal.timeout(60_000),
      })
      if (!pagerResponse.ok) {
        await supabase.rpc('log_platform_error', {
          p_source: 'automation',
          p_severity: 'error',
          p_message: 'Platform pager invocation failed',
          p_source_detail: 'platform-health-check.platform-pager',
          p_business_id: null,
          p_stack: null,
          p_client_event_id: crypto.randomUUID(),
        })
      }
    } catch {
      await supabase.rpc('log_platform_error', {
        p_source: 'automation',
        p_severity: 'error',
        p_message: 'Platform pager invocation failed',
        p_source_detail: 'platform-health-check.platform-pager',
        p_business_id: null,
        p_stack: null,
        p_client_event_id: crypto.randomUUID(),
      })
    }
  }

  return new Response(JSON.stringify({ checked: 1, results: [{ integration: 'supabase', status: supa.status, writeError: error?.message ?? null }] }), {
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })
})
