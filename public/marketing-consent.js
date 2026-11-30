(() => {
  if (window.__avenizeMarketingConsentLoaded) return
  window.__avenizeMarketingConsentLoaded = true

  const STORAGE_KEY = 'cookie_consent'
  const GTM_ID = 'GTM-KJT3DL6K'
  const defaults = { essential: true, analytics: false, marketing: false, functional: false }
  window.dataLayer = window.dataLayer || []
  window.gtag = window.gtag || function () { window.dataLayer.push(arguments) }
  window.gtag('consent', 'default', {
    analytics_storage: 'denied',
    ad_storage: 'denied',
    ad_user_data: 'denied',
    ad_personalization: 'denied',
    wait_for_update: 500,
  })
  let preferences = { ...defaults }

  const readPreferences = () => {
    try {
      const stored = localStorage.getItem(STORAGE_KEY)
      if (!stored) return null
      const parsed = JSON.parse(stored)
      return {
        essential: true,
        analytics: parsed.analytics === true,
        marketing: parsed.marketing === true,
        functional: parsed.functional === true,
      }
    } catch {
      return null
    }
  }

  const publishConsent = (prefs) => {
    window.gtag('consent', 'update', {
      analytics_storage: prefs.analytics ? 'granted' : 'denied',
      ad_storage: prefs.marketing ? 'granted' : 'denied',
      ad_user_data: prefs.marketing ? 'granted' : 'denied',
      ad_personalization: prefs.marketing ? 'granted' : 'denied',
    })
    window.dataLayer.push({
      event: 'avenizeConsentUpdate',
      avenizeAnalyticsConsent: prefs.analytics,
      avenizeMarketingConsent: prefs.marketing,
      avenizeFunctionalConsent: prefs.functional,
    })
  }

  const loadTagManager = (prefs) => {
    if ((!prefs.analytics && !prefs.marketing) || document.querySelector('script[data-avenize-marketing-gtm]')) return
    window.dataLayer = window.dataLayer || []
    window.dataLayer.push({ 'gtm.start': Date.now(), event: 'gtm.js', avenizeAnalyticsConsent: prefs.analytics, avenizeMarketingConsent: prefs.marketing })
    const script = document.createElement('script')
    script.async = true
    script.src = 'https://www.googletagmanager.com/gtm.js?id=' + encodeURIComponent(GTM_ID)
    script.dataset.avenizeMarketingGtm = 'true'
    document.head.appendChild(script)
  }

  const save = (prefs) => {
    preferences = { ...defaults, ...prefs, essential: true }
    localStorage.setItem(STORAGE_KEY, JSON.stringify({ ...preferences, timestamp: new Date().toISOString() }))
    publishConsent(preferences)
    loadTagManager(preferences)
    panel?.remove()
    panel = null
    settingsButton.hidden = false
  }

  const element = (tag, className, text) => {
    const node = document.createElement(tag)
    if (className) node.className = className
    if (text) node.textContent = text
    return node
  }

  const settingsButton = element('button', 'av-cookie-settings', 'Cookie settings')
  settingsButton.type = 'button'
  settingsButton.setAttribute('aria-label', 'Open cookie preferences')
  settingsButton.addEventListener('click', () => render())

  let panel
  const render = () => {
    panel?.remove()
    settingsButton.hidden = true
    panel = element('section', 'av-cookie-panel')
    panel.setAttribute('aria-label', 'Cookie preferences')
    panel.setAttribute('aria-live', 'polite')

    const heading = element('h2', 'av-cookie-title', 'Your privacy matters')
    const description = element('p', 'av-cookie-copy', 'Choose how Avenize may use optional cookies. Essential storage is always active. You can change your choice at any time. ')
    const policy = element('a', 'av-cookie-policy', 'Read our cookie policy')
    policy.href = '/cookies'
    description.append(policy)
    panel.append(heading, description)

    const choices = element('div', 'av-cookie-choices')
    const analytics = element('input')
    analytics.type = 'checkbox'
    analytics.checked = preferences.analytics
    analytics.id = 'av-cookie-analytics'
    const analyticsLabel = element('label', '', 'Analytics — help us understand site usage')
    analyticsLabel.htmlFor = analytics.id
    choices.append(analytics, analyticsLabel)

    const marketing = element('input')
    marketing.type = 'checkbox'
    marketing.checked = preferences.marketing
    marketing.id = 'av-cookie-marketing'
    const marketingLabel = element('label', '', 'Marketing — measure advertising and campaigns')
    marketingLabel.htmlFor = marketing.id
    choices.append(marketing, marketingLabel)
    panel.append(choices)

    const actions = element('div', 'av-cookie-actions')
    const reject = element('button', 'av-cookie-button av-cookie-secondary', 'Reject optional')
    reject.type = 'button'
    reject.addEventListener('click', () => save(defaults))
    const customize = element('button', 'av-cookie-button av-cookie-secondary', 'Save choices')
    customize.type = 'button'
    customize.addEventListener('click', () => save({
      ...preferences,
      analytics: analytics.checked,
      marketing: marketing.checked,
    }))
    const accept = element('button', 'av-cookie-button av-cookie-primary', 'Accept all')
    accept.type = 'button'
    accept.addEventListener('click', () => save({
      essential: true, analytics: true, marketing: true, functional: true,
    }))
    actions.append(reject, customize, accept)
    panel.append(actions)
    document.body.append(panel)
  }

  document.addEventListener('DOMContentLoaded', () => {
    preferences = readPreferences() || { ...defaults }
    document.body.append(settingsButton)
    const stored = readPreferences()
    if (stored) {
      preferences = stored
      publishConsent(preferences)
      loadTagManager(preferences)
    } else {
      render(true)
    }
  }, { once: true })
})()
