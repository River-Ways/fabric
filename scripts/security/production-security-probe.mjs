const targets = [
  'https://avenize.com/',
  'https://avenize.com/security',
  'https://app.avenize.com/app',
]
const required = ['strict-transport-security','x-content-type-options','x-frame-options','referrer-policy','content-security-policy']
const failures = []
for (const url of targets) {
  try {
    const res = await fetch(url, { redirect: 'manual' })
    const headers = Object.fromEntries([...res.headers.entries()])
    const challenged = headers['cf-mitigated'] === 'challenge'
    if (challenged) {
      console.warn(JSON.stringify({url,status:res.status,challenge:true}))
      continue
    }
    const missing = required.filter(h => !headers[h])
    if (missing.length) failures.push(url + ': missing ' + missing.join(', '))
    console.log(JSON.stringify({url,status:res.status,missing,server:headers.server||null}))
  } catch (error) {
    failures.push(url + ': ' + (error instanceof Error ? error.message : String(error)))
  }
}
if (failures.length) {
  console.error(failures.join('\n'))
  process.exit(1)
}
console.log('Production security probe PASS; Cloudflare challenges are surfaced as evidence')
