import { describe, expect, it } from 'vitest'
import {
  buildGatewayTarget,
  sanitizeMeasurementBody,
  sanitizeMeasurementParams,
} from '../../api/lib/measurementPrivacy.js'

describe('Vercel Google Tag Gateway privacy contract', () => {
  it('pins every upstream request to fps.goog and preserves the gateway path', () => {
    const incoming = new URL('https://avenize.com/api/metrics?path=%2Fmetrics%2F&id=G-Y3Z19CEEP8')
    const target = buildGatewayTarget(incoming)
    expect(target?.origin).toBe('https://fps.goog')
    expect(target?.pathname).toBe('/metrics/')
    expect(target?.searchParams.get('id')).toBe('G-Y3Z19CEEP8')
    expect(target?.searchParams.has('path')).toBe(false)
  })

  it('rejects arbitrary upstream hosts, paths outside the gateway and incorrect root tag IDs', () => {
    expect(buildGatewayTarget(new URL('https://avenize.com/api/metrics?path=https%3A%2F%2Fevil.example%2F'))).toBeNull()
    expect(buildGatewayTarget(new URL('https://avenize.com/api/metrics?path=%2Fadmin'))).toBeNull()
    expect(buildGatewayTarget(new URL('https://avenize.com/api/metrics?path=%2Fmetrics%2F&id=G-OTHER'))).toBeNull()
  })

  it('removes identity query parameters and sanitizes page locations', () => {
    const incoming = new URL('https://avenize.com/api/metrics?path=%2Fmetrics%2Fg%2Fcollect&email=person%40example.com&dl=https%3A%2F%2Fapp.avenize.com%2Fjoin%2Fsecret-token%3Futm_source%3Dnewsletter%26email%3Dperson%2540example.com')
    const target = buildGatewayTarget(incoming)
    expect(target?.searchParams.has('email')).toBe(false)
    expect(target?.searchParams.get('dl')).toBe('https://app.avenize.com/join/?utm_source=newsletter')
  })

  it('sanitizes form payloads and rejects unsupported body encodings', () => {
    const body = sanitizeMeasurementBody('email=person%40example.com&dl=https%3A%2F%2Fapp.avenize.com%2Fportal%2Fopaque-token%3Futm_campaign%3Dlaunch', 'application/x-www-form-urlencoded')
    const params = new URLSearchParams(body ?? '')
    expect(params.has('email')).toBe(false)
    expect(params.get('dl')).toBe('https://app.avenize.com/portal/?utm_campaign=launch')
    expect(sanitizeMeasurementBody('binary-payload', 'application/octet-stream')).toBeNull()
  })

  it('recursively removes identity fields from JSON event payloads', () => {
    const body = sanitizeMeasurementBody(JSON.stringify({
      event_name: 'page_view',
      email: 'person@example.com',
      user: { phone: '+2348012345678', plan: 'starter' },
      page_location: 'https://avenize.com/pricing?email=person%40example.com&utm_source=search',
    }), 'application/json')
    const parsed = JSON.parse(body ?? '{}')
    expect(parsed.email).toBeUndefined()
    expect(parsed.user.phone).toBeUndefined()
    expect(parsed.user.plan).toBe('starter')
    expect(parsed.page_location).toBe('https://avenize.com/pricing?utm_source=search')
  })

  it('removes direct identity parameters from event query strings', () => {
    const params = new URLSearchParams('en=page_view&uid=private-id&ep.email=person%40example.com&currency=NGN')
    sanitizeMeasurementParams(params)
    expect(params.has('uid')).toBe(false)
    expect(params.has('ep.email')).toBe(false)
    expect(params.get('currency')).toBe('NGN')
  })
})
