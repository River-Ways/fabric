#!/usr/bin/env node
/**
 * Build privacy-safe, consistently named Avenize campaign URLs.
 *
 * This is a local utility: it does not publish content, contact prospects,
 * call analytics providers, or write to production systems.
 */

import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const ALLOWED_HOSTS = new Set(['avenize.com', 'www.avenize.com', 'app.avenize.com'])
const TRACKING_KEYS = ['utm_source', 'utm_medium', 'utm_campaign', 'utm_content', 'utm_term']
const SENSITIVE_QUERY_KEYS = /^(?:email|e-mail|phone|mobile|password|token|access_token|refresh_token|id_token|invite|invitation|invite_code|session|auth|auth_code|authorization|code|state|otp|verification)$/i
const EMAIL_LIKE = /[^\s@]+@[^\s@]+\.[^\s@]+/
const LONG_DIGIT_SEQUENCE = /(?:\d[\s().+-]*){8,}/

export function normalizeCampaignTag(value, label = 'campaign value') {
  if (typeof value !== 'string' || !value.trim()) {
    throw new Error(`${label} is required`)
  }

  const normalized = value.trim().toLowerCase().replace(/\s+/g, '-')
  if (EMAIL_LIKE.test(normalized) || LONG_DIGIT_SEQUENCE.test(normalized)) {
    throw new Error(`${label} appears to contain personal information; use a non-identifying label`)
  }
  if (!/^[a-z0-9][a-z0-9._-]{0,79}$/.test(normalized)) {
    throw new Error(`${label} must use 1–80 lowercase letters, numbers, dots, underscores or hyphens`)
  }
  return normalized
}

export function buildCampaignUrl({ url, source, medium, campaign, content, term }) {
  let destination
  try {
    destination = new URL(url)
  } catch {
    throw new Error('A valid absolute destination URL is required')
  }

  if (destination.protocol !== 'https:') {
    throw new Error('Campaign destinations must use HTTPS')
  }
  if (!ALLOWED_HOSTS.has(destination.hostname.toLowerCase())) {
    throw new Error('Campaign destinations must use an approved Avenize host: avenize.com or app.avenize.com')
  }
  if (destination.port && destination.port !== '443') {\n    throw new Error('Campaign destinations must use the standard HTTPS port')\n  }\n  if (destination.username || destination.password) {
    throw new Error('Destination URLs must not contain embedded credentials')
  }
  for (const key of destination.searchParams.keys()) {
    if (SENSITIVE_QUERY_KEYS.test(key)) {
      throw new Error(`Destination URL contains a sensitive query parameter: ${key}`)
    }
  }

  const tags = {
    utm_source: normalizeCampaignTag(source, 'source'),
    utm_medium: normalizeCampaignTag(medium, 'medium'),
    utm_campaign: normalizeCampaignTag(campaign, 'campaign'),
  }
  if (content != null && content !== '') tags.utm_content = normalizeCampaignTag(content, 'content')
  if (term != null && term !== '') tags.utm_term = normalizeCampaignTag(term, 'term')

  for (const key of TRACKING_KEYS) destination.searchParams.delete(key)
  for (const [key, value] of Object.entries(tags)) destination.searchParams.set(key, value)
  return destination.toString()
}

function readArgs(argv) {
  const values = {}
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index]
    if (arg === '--help' || arg === '-h') return { help: true }
    if (!arg.startsWith('--')) throw new Error(`Unexpected argument: ${arg}`)
    const key = arg.slice(2)
    if (!['url', 'source', 'medium', 'campaign', 'content', 'term'].includes(key)) {
      throw new Error(`Unknown option: ${arg}`)
    }
    const value = argv[index + 1]
    if (!value || value.startsWith('--')) throw new Error(`Missing value for ${arg}`)
    values[key] = value
    index += 1
  }
  return values
}

function usage() {
  return [
    'Avenize campaign link builder',
    '',
    'Usage:',
    '  npm run growth:link -- --url https://avenize.com/pricing --source linkedin --medium organic_social --campaign 2027-01-pricing',
    '',
    'Optional:',
    '  --content carousel-01',
    '  --term business-software',
    '',
    'Only HTTPS Avenize destinations are accepted. Do not put names, email addresses,',
    'phone numbers or other personal information in campaign tags.',
  ].join('\n')
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    const args = readArgs(process.argv.slice(2))
    if (args.help) {
      process.stdout.write(`${usage()}\n`)
    } else {
      process.stdout.write(`${buildCampaignUrl(args)}\n`)
    }
  } catch (error) {
    process.stderr.write(`Growth link error: ${error instanceof Error ? error.message : String(error)}\n\n${usage()}\n`)
    process.exitCode = 1
  }
}
