import http from 'k6/http'
import { check, sleep } from 'k6'

const target = __ENV.K6_TARGET_URL || 'https://avenize.com'
const vus = Number(__ENV.K6_VUS || 5)
const duration = __ENV.K6_DURATION || '30s'

export const options = {
  vus,
  duration,
  thresholds: {
    http_req_failed: ['rate<0.05'],
    http_req_duration: ['p(95)<3000'],
  },
}

export default function () {
  const response = http.get(target, {
    redirects: 5,
    tags: { surface: 'marketing' },
  })

  check(response, {
    'target responds': (r) => r.status >= 200 && r.status < 400,
    'target is not a server error': (r) => r.status < 500,
  })

  sleep(1)
}
