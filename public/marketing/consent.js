(() => {
  const MEASUREMENT_ID = document.currentScript?.dataset.measurementId || ''
  const HAS_MEASUREMENT_ID = /^G-[A-Z0-9]+$/.test(MEASUREMENT_ID)
  const STORAGE_KEY = 'avenize_marketing_consent_v1'

  const banner = document.getElementById('avenize-consent-banner')
  const preferencesPanel = document.getElementById('avenize-consent-preferences')
  const analyticsInput = document.getElementById('avenize-consent-analytics')
  const advertisingInput = document.getElementById('avenize-consent-advertising')
  const acceptButton = document.getElementById('avenize-consent-accept')
  const rejectButton = document.getElementById('avenize-consent-reject')
  const manageButton = document.getElementById('avenize-consent-manage')
  const saveButton = document.getElementById('avenize-consent-save')
  const footerManage = document.getElementById('avenize-open-consent')
  const floatingManage = document.getElementById('avenize-consent-floating')

  if (!banner || !preferencesPanel || !analyticsInput || !advertisingInput) return

  window.dataLayer = window.dataLayer || []
  window.gtag = window.gtag || function () {
    window.dataLayer.push(arguments)
  }

  const consentPayload = (choice) => ({
    analytics_storage: choice.analytics ? 'granted' : 'denied',
    ad_storage: choice.advertising ? 'granted' : 'denied',
    ad_user_data: choice.advertising ? 'granted' : 'denied',
    ad_personalization: choice.advertising ? 'granted' : 'denied',
    functionality_storage: 'granted',
    security_storage: 'granted',
  })

  const readSavedConsent = () => {
    try {
      const raw = window.localStorage.getItem(STORAGE_KEY)
      if (!raw) return null
      const parsed = JSON.parse(raw)
      if (parsed?.version !== 1 || typeof parsed.analytics !== 'boolean' || typeof parsed.advertising !== 'boolean') return null
      return { analytics: parsed.analytics, advertising: parsed.advertising }
    } catch {
      return null
    }
  }

  let currentConsent = readSavedConsent()

  const showPreferences = () => {
    analyticsInput.checked = Boolean(currentConsent?.analytics)
    advertisingInput.checked = Boolean(currentConsent?.advertising)
    preferencesPanel.hidden = false
    if (manageButton) manageButton.setAttribute('aria-expanded', 'true')
  }

  const showBanner = (withPreferences = false) => {
    banner.hidden = false
    preferencesPanel.hidden = !withPreferences
    if (manageButton) manageButton.setAttribute('aria-expanded', String(withPreferences))
    if (floatingManage) floatingManage.hidden = true
    if (withPreferences) showPreferences()
  }

  const hideBanner = () => {
    banner.hidden = true
    preferencesPanel.hidden = true
    if (manageButton) manageButton.setAttribute('aria-expanded', 'false')
    if (floatingManage) floatingManage.hidden = false
  }

  const loadGoogleTag = (choice) => {
    if (!choice.analytics || !HAS_MEASUREMENT_ID || window.__avenizeMarketingGtagLoaded) return
    window.__avenizeMarketingGtagLoaded = true

    const script = document.createElement('script')
    script.async = true
    script.src = 'https://www.googletagmanager.com/gtag/js?id=' + encodeURIComponent(MEASUREMENT_ID)
    script.dataset.avenizeMarketingGtag = 'true'
    document.head.appendChild(script)

    window.gtag('js', new Date())
    window.gtag('config', MEASUREMENT_ID, {
      send_page_view: true,
      allow_google_signals: Boolean(choice.advertising),
    })
  }

  const applyConsent = (choice, persist = true) => {
    currentConsent = {
      analytics: Boolean(choice.analytics),
      advertising: Boolean(choice.advertising),
    }

    window.__avenizeMarketingConsent = { ...currentConsent }
    window.gtag('consent', 'update', consentPayload(currentConsent))

    if (persist) {
      try {
        window.localStorage.setItem(STORAGE_KEY, JSON.stringify({
          version: 1,
          ...currentConsent,
          updatedAt: new Date().toISOString(),
        }))
      } catch {
        // The current choice still applies to this page view when storage is blocked.
      }
    }

    loadGoogleTag(currentConsent)
    hideBanner()
  }

  if (currentConsent) {
    applyConsent(currentConsent, false)
  } else {
    showBanner()
  }

  acceptButton?.addEventListener('click', () => applyConsent({ analytics: true, advertising: true }))
  rejectButton?.addEventListener('click', () => applyConsent({ analytics: false, advertising: false }))
  manageButton?.addEventListener('click', () => {
    if (preferencesPanel.hidden) showPreferences()
    else {
      preferencesPanel.hidden = true
      manageButton.setAttribute('aria-expanded', 'false')
    }
  })
  saveButton?.addEventListener('click', () => applyConsent({
    analytics: analyticsInput.checked,
    advertising: advertisingInput.checked,
  }))

  const openPreferences = (event) => {
    event?.preventDefault()
    showBanner(true)
  }
  footerManage?.addEventListener('click', openPreferences)
  floatingManage?.addEventListener('click', openPreferences)

  document.addEventListener('click', (event) => {
    if (!currentConsent?.analytics || !(event.target instanceof Element)) return
    const link = event.target.closest('a[href]')
    if (!link) return

    const destination = new URL(link.href, window.location.href).pathname
    const ctaType = destination === '/signup' ? 'signup' : destination === '/pricing' ? 'pricing' : null
    if (!ctaType) return

    const ctaLocation = link.closest('.home-hero') ? 'hero'
      : link.closest('.home-final') ? 'final'
        : link.closest('.home-footer') ? 'footer'
          : 'navigation'

    window.gtag('event', 'cta_click', {
      cta_type: ctaType,
      cta_location: ctaLocation,
      destination,
      transport_type: 'beacon',
    })
  })

  document.documentElement.dataset.avenizeConsentReady = 'true'
})()
