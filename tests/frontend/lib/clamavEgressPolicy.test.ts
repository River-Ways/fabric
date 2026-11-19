import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const worker = readFileSync(resolve(process.cwd(), 'infra/clamav-scanner/src/index.ts'), 'utf8')
const entrypoint = readFileSync(resolve(process.cwd(), 'infra/clamav-scanner/entrypoint.sh'), 'utf8')
const scanner = readFileSync(resolve(process.cwd(), 'infra/clamav-scanner/server.py'), 'utf8')
const readme = readFileSync(resolve(process.cwd(), 'infra/clamav-scanner/README.md'), 'utf8')

describe('ClamAV scanner outbound security', () => {
  it('disables general container internet access and intercepts only the official FreshClam mirror', () => {
    expect(worker).toContain('enableInternet: false')
    expect(worker).toContain('interceptOutboundHttp(FRESHCLAM_HOST')
    expect(worker).toContain('interceptOutboundHttps(FRESHCLAM_HOST')
    expect(worker).toContain('const FRESHCLAM_HOST = "database.clamav.net"')
  })

  it('restricts the trusted egress handler to the exact mirror and safe HTTP methods', () => {
    expect(worker).toContain('url.hostname !== FRESHCLAM_HOST')
    expect(worker).toContain('!["GET", "HEAD"].includes(request.method)')
    expect(worker).toContain('Outbound destination denied')
    expect(worker).toContain('fetch(request, { redirect: "manual" })')
  })

  it('trusts the ephemeral interception CA before FreshClam starts', () => {
    expect(entrypoint).toContain('/etc/cloudflare/certs/cloudflare-containers-ca.crt')
    expect(entrypoint).toContain('freshclam --no-dns --stdout')
    expect(scanner).toContain('freshclam --no-dns --stdout')
    expect(entrypoint).toContain('update-ca-certificates')
    expect(entrypoint.indexOf('update-ca-certificates')).toBeLessThan(entrypoint.indexOf('freshclam --stdout'))
  })

  it('documents that other hosts and non-HTTP egress remain blocked', () => {
    expect(readme).toContain('Runtime egress is default-deny')
    expect(readme).toContain('Redirects to any other host')
    expect(readme).toContain('FreshClam runs with `--no-dns`')
    expect(readme).toContain('current.cvd.clamav.net')
  })
})
