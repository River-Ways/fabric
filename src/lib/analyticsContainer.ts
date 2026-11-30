const MARKETING_GTM_CONTAINER = 'GTM-KJT3DL6K'
const APP_GTM_CONTAINER = 'GTM-P5V9QWQX'

/** Return the GTM container assigned to the current Avenize web surface. */
export function getAvenizeGtmContainerId(hostname: string): string {
  const host = hostname.toLowerCase().replace(/\.$/, '')
  return host === 'avenize.com' || host === 'www.avenize.com'
    ? MARKETING_GTM_CONTAINER
    : APP_GTM_CONTAINER
}
