import { spawn } from 'node:child_process'

export async function evaluateProbeResponse(response, expected) {
  const external = response.headers.get('cf-mitigated') === 'challenge'
  if (response.status !== expected.status) {
    return { ok: false, external, reason: `expected HTTP ${expected.status}, received ${response.status}` }
  }
  for (const [name, pattern] of Object.entries(expected.headers ?? {})) {
    const actual = response.headers.get(name)
    if (!actual || !pattern.test(actual)) {
      return { ok: false, external, reason: `header ${name} missing or incorrect` }
    }
  }
  if (expected.bodyIncludes) {
    const body = await response.text()
    const required = Array.isArray(expected.bodyIncludes) ? expected.bodyIncludes : [expected.bodyIncludes]
    if (required.some((value) => !body.includes(value))) {
      return { ok: false, external, reason: 'served content did not contain the expected directive' }
    }
  }
  return { ok: true, external: false, reason: null }
}

export function runCommand(command, args, env = {}) {
  return new Promise((resolve) => {
    const child = spawn(command, args, {
      stdio: 'pipe',
      shell: false,
      env: { ...process.env, ...env },
    })
    let stdout = ''
    let stderr = ''
    child.stdout.on('data', (chunk) => { stdout += chunk.toString() })
    child.stderr.on('data', (chunk) => { stderr += chunk.toString() })
    child.on('close', (code) => resolve({ code: code ?? 1, stdout, stderr }))
    child.on('error', (error) => resolve({ code: 127, stdout, stderr: `${stderr}${error.message}` }))
  })
}
