import { verifyTurnstileToken } from './turnstile.ts'

const allowedOrigins = ['https://app.avenize.com', 'https://avenize.com']

Deno.test('optional Turnstile bypass is explicit when no secret or token is configured', async () => {
  const ok = await verifyTurnstileToken({
    token: null,
    secret: undefined,
    required: false,
    allowedOrigins,
  })
  if (!ok) throw new Error('optional unconfigured Turnstile should not break existing passkey sign-in')
})

Deno.test('required Turnstile fails closed when secret or token is missing', async () => {
  const missingSecret = await verifyTurnstileToken({
    token: 'token',
    secret: undefined,
    required: true,
    allowedOrigins,
  })
  const missingToken = await verifyTurnstileToken({
    token: null,
    secret: 'test-secret',
    required: true,
    allowedOrigins,
  })
  if (missingSecret || missingToken) throw new Error('required Turnstile must fail closed when configuration is incomplete')
})

Deno.test('siteverify success is accepted only for an allowed hostname and origin', async () => {
  let capturedBody = ''
  const ok = await verifyTurnstileToken({
    token: 'valid-token',
    secret: 'test-secret',
    required: true,
    remoteIp: '203.0.113.10',
    origin: 'https://app.avenize.com',
    allowedOrigins,
    fetcher: async (_input, init) => {
      capturedBody = String(init?.body ?? '')
      return new Response(JSON.stringify({ success: true, hostname: 'app.avenize.com' }), { status: 200 })
    },
  })
  if (!ok) throw new Error('valid token for an allowed hostname should pass')
  if (!capturedBody.includes('secret=test-secret') || !capturedBody.includes('response=valid-token') || !capturedBody.includes('remoteip=203.0.113.10')) {
    throw new Error('siteverify request must contain the secret, token and trusted remote IP')
  }
})

Deno.test('Turnstile rejects an untrusted origin or hostname', async () => {
  const originRejected = await verifyTurnstileToken({
    token: 'valid-token',
    secret: 'test-secret',
    required: true,
    origin: 'https://attacker.example',
    allowedOrigins,
    fetcher: async () => new Response(JSON.stringify({ success: true, hostname: 'app.avenize.com' }), { status: 200 }),
  })
  const hostnameRejected = await verifyTurnstileToken({
    token: 'valid-token',
    secret: 'test-secret',
    required: true,
    origin: 'https://app.avenize.com',
    allowedOrigins,
    fetcher: async () => new Response(JSON.stringify({ success: true, hostname: 'attacker.example' }), { status: 200 }),
  })
  if (originRejected || hostnameRejected) throw new Error('untrusted origin and hostname must be rejected')
})

Deno.test('Turnstile rejects unsuccessful and unavailable siteverify responses', async () => {
  const unsuccessful = await verifyTurnstileToken({
    token: 'invalid-token',
    secret: 'test-secret',
    required: true,
    allowedOrigins,
    fetcher: async () => new Response(JSON.stringify({ success: false }), { status: 200 }),
  })
  const unavailable = await verifyTurnstileToken({
    token: 'valid-token',
    secret: 'test-secret',
    required: true,
    allowedOrigins,
    fetcher: async () => new Response('unavailable', { status: 503 }),
  })
  if (unsuccessful || unavailable) throw new Error('failed siteverify responses must be rejected')
})
