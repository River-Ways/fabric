import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const migration = readFileSync(resolve(process.cwd(), 'supabase/migrations/20261228190000_business_digest_delivery_pipeline.sql'), 'utf8')
const notifications = readFileSync(resolve(process.cwd(), 'src/pages/Notifications.tsx'), 'utf8')
const emailService = readFileSync(resolve(process.cwd(), 'supabase/functions/email-service/index.ts'), 'utf8')
const webhook = readFileSync(resolve(process.cwd(), 'supabase/functions/resend-webhook/index.ts'), 'utf8')

describe('business digest delivery contract', () => {
  it('requires explicit daily and weekly cadence preferences', () => {
    expect(migration).toContain('email_daily_digest boolean NOT NULL DEFAULT false')
    expect(migration).toContain("email_weekly_digest SET DEFAULT false")
    expect(migration).toContain("p_digest_type = 'daily' AND COALESCE(v_preferences.email_daily_digest, false) = false")
    expect(migration).toContain("p_digest_type = 'weekly' AND COALESCE(v_preferences.email_weekly_digest, false) = false")
    expect(notifications).toContain('email_daily_digest: false')
    expect(notifications).toContain('email_weekly_digest: false')
    expect(notifications).toContain('Daily Business Summary')
    expect(notifications).toContain('Weekly Business Summary')
    expect(notifications).toContain('Email Preferences')
    expect(notifications).not.toContain('Marketing Emails')
  })

  it('queues digest mail through the canonical transactional email ledger', () => {
    expect(migration).toContain("public.queue_email(")
    expect(migration).toContain("'business_digest'")
    expect(migration).toContain("'queued'")
    expect(migration).not.toMatch(/delivery_status\)\s*VALUES[\s\S]{0,200}'sent'/)
    expect(migration).toContain('pg_advisory_xact_lock')
  })

  it('does not expose the internal composer or scheduled runner to authenticated users', () => {
    expect(migration).toContain('REVOKE ALL ON FUNCTION public.compose_business_digest_internal(UUID, TEXT) FROM PUBLIC, anon, authenticated')
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.run_scheduled_business_digests(text) TO service_role')
    expect(migration).toContain('REVOKE ALL ON FUNCTION public.run_scheduled_business_digests(text) FROM PUBLIC, anon, authenticated')
  })

  it('records provider acceptance separately from confirmed delivery webhooks', () => {
    expect(emailService).toContain('syncDigestDelivery(event, \'sent\')')
    expect(emailService).toContain('syncDigestDelivery({ ...event, error: message }, \'failed\')')
    expect(emailService).toContain('syncDigestDelivery(event, event.status)')
    expect(webhook).toContain('delivery_status: digestStatus')
    expect(webhook).toContain("effectiveStatus === 'delivered' || effectiveStatus === 'opened'")
    expect(migration).toContain("delivery_status = 'unverified'")
  })

  it('escapes business-derived summary text before placing it in HTML email', () => {
    expect(migration).toContain("replace(replace(replace(COALESCE(v_summary_text")
    expect(migration).toContain("replace(v_summary_html, E'\\n', '<br>')")
    expect(migration).toContain("'business_name_html', v_business_name_html")
    expect(migration).toContain("v_incomplete_sources := array_append(v_incomplete_sources, 'invoices')")
    expect(migration).toContain("'unavailable_sources', to_jsonb(v_incomplete_sources)")
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.queue_email(UUID, TEXT, TEXT, JSONB, UUID) TO service_role')
    expect(migration).toContain("IF p_digest_type IS NULL OR p_digest_type NOT IN ('daily', 'weekly') THEN")
  })
})
