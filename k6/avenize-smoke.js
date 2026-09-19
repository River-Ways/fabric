import http from 'k6/http'
import { check, sleep } from 'k6'

export const options = {
  vus: Number(__ENV.VUS || 5),
  duration: __ENV.DURATION || '30s',
  thresholds: {
    http_req_failed: ['rate<0.02'],
    http_req_duration: ['p(95)<1500'],
  },
}

const base = (__ENV.BASE_URL || 'https://app.avenize.com').replace(/\/$/, '')

export default function () {
  const responses = [
    http.get(`${base}/`),
    http.get(`${base}/onboarding`),
    http.get(`${base}/signup`),
    http.get(`${base}/login`),
  ]

  for (const response of responses) {
    check(response, {
      'status < 400': (r) => r.status < 400,
    })
  }

  sleep(1)
}
