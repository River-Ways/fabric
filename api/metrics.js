import {
  buildGatewayTarget,
  sanitizeMeasurementBody,
} from './lib/measurementPrivacy.js'

const MAX_BODY_BYTES = 1_000_000

async function readBody(request) {
  const chunks = []
  let size = 0
  for await (const chunk of request) {
    const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk)
    size += buffer.length
    if (size > MAX_BODY_BYTES) throw new Error('payload-too-large')
    chunks.push(buffer)
  }
  return Buffer.concat(chunks).toString('utf8')
}

function sendError(response, status, message) {
  response.statusCode = status
  response.setHeader('Cache-Control', 'no-store')
  response.setHeader('X-Content-Type-Options', 'nosniff')
  response.end(message)
}

export default async function handler(request, response) {
  const method = request.method ?? 'GET'
  if (!['GET', 'POST', 'HEAD'].includes(method)) {
    response.setHeader('Allow', 'GET, POST, HEAD')
    return sendError(response, 405, 'Method Not Allowed')
  }

  let incomingUrl
  try {
    incomingUrl = new URL(request.url ?? '/', 'https://avenize.com')
  } catch {
    return sendError(response, 400, 'Bad Request')
  }

  const target = buildGatewayTarget(incomingUrl)
  if (!target) return sendError(response, 404, 'Not Found')

  let body
  if (method !== 'GET' && method !== 'HEAD') {
    let raw
    try {
      raw = await readBody(request)
    } catch (error) {
      if (error instanceof Error && error.message === 'payload-too-large') {
        return sendError(response, 413, 'Payload Too Large')
      }
      return sendError(response, 400, 'Bad Request')
    }
    const contentType = request.headers['content-type']
    body = sanitizeMeasurementBody(raw, typeof contentType === 'string' ? contentType : '')
    if (body === null) return sendError(response, 415, 'Unsupported Measurement Payload')
  }

  // Forward only the small set of headers required by the tag gateway.
  // Never relay cookies, bearer credentials, caller IP/forwarding headers,
  // referrers, or other application request metadata.
  const headers = new Headers()
  for (const name of ['accept', 'content-type', 'user-agent']) {
    const value = request.headers[name]
    if (typeof value === 'string') headers.set(name, value)
  }
  headers.set('X-Gtg-Implementation', 'Snippet')
  headers.set('X-Gtg-Tag-Id', 'G-Y3Z19CEEP8')

  try {
    const init = { method, headers, redirect: 'manual' }
    if (body !== undefined) init.body = body
    const upstream = await fetch(target.toString(), init)
    if (upstream.status >= 300 && upstream.status < 400) {
      return sendError(response, 502, 'Measurement Gateway Redirect Rejected')
    }

    response.statusCode = upstream.status
    response.setHeader('Cache-Control', 'no-store')
    response.setHeader('Strict-Transport-Security', 'max-age=63072000; includeSubDomains')
    response.setHeader('X-Content-Type-Options', 'nosniff')
    response.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin')
    const contentType = upstream.headers.get('content-type')
    if (contentType) response.setHeader('Content-Type', contentType)
    if (method === 'HEAD' || !upstream.body) return response.end()
    response.end(Buffer.from(await upstream.arrayBuffer()))
  } catch {
    return sendError(response, 502, 'Measurement Gateway Unavailable')
  }
}
