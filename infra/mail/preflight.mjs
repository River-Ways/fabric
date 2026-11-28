#!/usr/bin/env node
/**
 * Avenize Mail infrastructure preflight.
 *
 * Read-only checks only. Does not change DNS, firewall rules, cloud settings,
 * mail-server configuration, or send messages.
 *
 * Usage:
 *   node infra/mail/preflight.mjs --domain example.com --hostname mail.example.com --ip 203.0.113.10
 * Optional:
 *   --dkim-selector default
 */
import { lookup, resolveMx, resolveTxt, reverse } from 'node:dns/promises'
import net from 'node:net'

const args = Object.fromEntries(process.argv.slice(2).reduce((pairs, item, index, all) => {
  if (!item.startsWith('--')) return pairs
  pairs.push([item.slice(2), all[index + 1] && !all[index + 1].startsWith('--') ? all[index + 1] : ''])
  return pairs
}, []))

const domain = (args.domain || '').toLowerCase().replace(/\.$/, '')
const hostname = (args.hostname || '').toLowerCase().replace(/\.$/, '')
const publicIp = args.ip || ''
const selector = args['dkim-selector'] || 'default'

if (!domain || !hostname || !publicIp) {
  console.error('Usage: node infra/mail/preflight.mjs --domain <mail-domain> --hostname <mail-hostname> --ip <static-public-ip> [--dkim-selector <selector>]')
  process.exit(2)
}

const checks = []
const add = (name, ok, detail) => checks.push({ name, ok, detail })
const isIPv4 = value => net.isIP(value) === 4

async function tcpProbe(host, port, timeoutMs = 5000) {
  return new Promise(resolveProbe => {
    const socket = net.createConnection({ host, port })
    const finish = result => {
      socket.destroy()
      resolveProbe(result)
    }
    socket.setTimeout(timeoutMs, () => finish({ ok: false, detail: 'connection timed out' }))
    socket.once('connect', () => finish({ ok: true, detail: 'TCP connection established' }))
    socket.once('error', error => finish({ ok: false, detail: error.code || error.message }))
  })
}

try {
  const records = await lookup(hostname, { all: true, verbatim: true })
  const matches = records.some(record => record.address === publicIp)
  add('mail hostname A/AAAA', matches, matches ? hostname + ' resolves to the expected IP' : JSON.stringify(records))
} catch (error) {
  add('mail hostname A/AAAA', false, error.code || error.message)
}

try {
  const mx = await resolveMx(domain)
  const matches = mx.some(record => record.exchange.replace(/\.$/, '').toLowerCase() === hostname)
  add('MX record', matches, matches ? domain + ' routes to ' + hostname : JSON.stringify(mx))
} catch (error) {
  add('MX record', false, error.code || error.message)
}

try {
  const ptr = await reverse(publicIp)
  const matches = ptr.some(name => name.replace(/\.$/, '').toLowerCase() === hostname)
  add('reverse DNS / PTR', matches, matches ? publicIp + ' reverses to ' + hostname : JSON.stringify(ptr))
} catch (error) {
  add('reverse DNS / PTR', false, error.code || error.message)
}

try {
  const txt = (await resolveTxt(domain)).flat().join(' ')
  const hasSpf = /(?:^|\s)v=spf1\b/i.test(txt)
  const includesIp = new RegExp('(?:^|\\s)ip4:' + publicIp.replace(/\./g, '\\.') + '(?:\\s|$)', 'i').test(txt)
  add('SPF policy', hasSpf && includesIp, hasSpf ? (includesIp ? 'SPF includes the expected sending IP' : 'SPF exists but does not include the expected sending IP') : 'No SPF TXT record found')
} catch (error) {
  add('SPF policy', false, error.code || error.message)
}

try {
  const txt = (await resolveTxt('_dmarc.' + domain)).flat().join(' ')
  add('DMARC policy', /v=DMARC1/i.test(txt), txt || 'No DMARC TXT record found')
} catch (error) {
  add('DMARC policy', false, error.code || error.message)
}

try {
  const txt = (await resolveTxt(selector + '._domainkey.' + domain)).flat().join(' ')
  add('DKIM selector', /v=DKIM1|p=/i.test(txt), txt ? 'DKIM TXT record exists for selector ' + selector : 'No DKIM TXT record found')
} catch (error) {
  add('DKIM selector', false, error.code || error.message)
}

const smtp = await tcpProbe('gmail-smtp-in.l.google.com', 25)
add('outbound TCP/25', smtp.ok, smtp.detail)

for (const check of checks) {
  console.log((check.ok ? 'PASS' : 'BLOCK') + '  ' + check.name + ' — ' + check.detail)
}
const failed = checks.filter(check => !check.ok)
console.log('\n' + (checks.length - failed.length) + '/' + checks.length + ' checks passed.')
if (failed.length) process.exitCode = 1
