export const REQUIRED_PRODUCTION_HEADERS = [
  'strict-transport-security',
  'x-content-type-options',
  'x-frame-options',
  'referrer-policy',
  'content-security-policy',
]

/**
 * Classify a real production probe response without treating a challenge,
 * redirect, or HTTP error as a successful verification.
 *
 * @param {{url:string,status:number,headers:Headers,requiredHeaders?:string[]}} input
 * @returns {{state:'pass'|'fail'|'blocked',url:string,status:number,missing?:string[],reason?:string,cfRay?:string,cfMitigated?:string,server?:string}}
 */
export function classifyProductionResponse({ url, status, headers, requiredHeaders = REQUIRED_PRODUCTION_HEADERS }) {
  const normalized = new Map([...headers.entries()].map(([key, value]) => [key.toLowerCase(), value]))
  if (normalized.get('cf-mitigated')?.toLowerCase() === 'challenge') {
    return {
      state: 'blocked',
      url,
      status,
      reason: 'Cloudflare challenge prevented inspection of the origin response headers; the response does not identify which Cloudflare security product issued it.',
      cfRay: normalized.get('cf-ray'),
      cfMitigated: normalized.get('cf-mitigated'),
      server: normalized.get('server'),
    }
  }

  if (status >= 300 && status < 400) {
    return {
      state: 'blocked',
      url,
      status,
      reason: 'Redirect was not followed; the destination response remains unverified.',
    }
  }

  if (status < 200 || status >= 400) {
    return {
      state: 'fail',
      url,
      status,
      reason: 'Unexpected HTTP error status; this response cannot certify production security.',
    }
  }

  const missing = requiredHeaders.filter((header) => !normalized.has(header.toLowerCase()))
  if (missing.length) {
    return {
      state: 'fail',
      url,
      status,
      missing,
      reason: 'Required security headers are missing from the observed response.',
    }
  }

  return { state: 'pass', url, status, missing: [] }
}
