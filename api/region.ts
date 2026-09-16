export default function region(request: Request) {
  const country = (request.headers.get('x-vercel-ip-country') || request.headers.get('cf-ipcountry') || '').trim().toUpperCase()
  const validCountry = /^[A-Z]{2}$/.test(country) ? country : null

  return new Response(JSON.stringify({ country_code: validCountry, source: validCountry ? 'ip' : 'global_default' }), {
    status: 200,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'private, no-store',
    },
  })
}
