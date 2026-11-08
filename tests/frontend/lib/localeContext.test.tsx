import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, it, beforeEach } from 'vitest'
import { LocaleProvider, useLocale, getLiveTranslationCoverage, LANGUAGES } from '../../../src/lib/LocaleContext'
import { GLOBAL_LANGUAGE_REGISTRY, GLOBAL_LANGUAGE_TARGET, LIVE_LANGUAGE_CODES, PLANNED_LANGUAGE_CODES } from '../../../src/lib/languageRegistry'
import { getActiveCurrency, getActiveLocale, getActiveTimeZone } from '../../../src/lib/localizationRuntime'
import { formatDate } from '../../../src/lib/format'
import { CURRENCY_CATALOG } from '../../../src/lib/currencyCatalog'

function Probe() {
  const { locale, setLanguage, t } = useLocale()
  return (
    <div>
      <span data-testid="language">{locale.language}</span>
      <span data-testid="dashboard">{t('dashboard')}</span>
      <span data-testid="timezone">{locale.timezone}</span>
      <button onClick={() => setLanguage('fr')}>French</button>
    </div>
  )
}

describe('LocaleProvider runtime foundation', () => {
  beforeEach(() => {
    window.localStorage.clear()
    document.documentElement.lang = 'en'
    document.documentElement.dir = 'ltr'
    Object.defineProperty(window.navigator, 'language', { configurable: true, value: 'en-NG' })
  })

  it('changes language, direction and persists the selection', async () => {
    const user = userEvent.setup()
    render(
      <LocaleProvider>
        <Probe />
      </LocaleProvider>,
    )

    await user.click(screen.getByRole('button', { name: 'French' }))

    expect(screen.getByTestId('language')).toHaveTextContent('fr')
    expect(screen.getByTestId('dashboard')).toHaveTextContent('Tableau de bord')
    expect(document.documentElement.lang).toBe('fr-FR')
    expect(document.documentElement.dir).toBe('ltr')
    expect(JSON.parse(window.localStorage.getItem('avenize.locale') || '{}').language).toBe('fr')
    expect(getActiveLocale()).toBe('fr-FR')
  })


  it('allows currency selection independently from locale and persists it', async () => {
    const user = userEvent.setup()
    function CurrencyProbe() {
      const { currency, setCurrency } = useLocale()
      return (
        <>
          <span data-testid="currency">{currency}</span>
          <button onClick={() => setCurrency('USD')}>USD</button>
          <button onClick={() => setCurrency('INVALID')}>Invalid currency</button>
        </>
      )
    }

    render(<LocaleProvider><CurrencyProbe /></LocaleProvider>)
    await user.click(screen.getByRole('button', { name: 'USD' }))

    expect(screen.getByTestId('currency')).toHaveTextContent('USD')
    expect(getActiveCurrency()).toBe('USD')
    expect(window.localStorage.getItem('avenize.currency')).toBe('USD')

    await user.click(screen.getByRole('button', { name: 'Invalid currency' }))
    expect(screen.getByTestId('currency')).toHaveTextContent('USD')
  })

  it('allows a valid workspace timezone and applies it to formatted dates', async () => {
    const user = userEvent.setup()
    function TimezoneProbe() {
      const { locale, setTimezone } = useLocale()
      return (
        <>
          <span data-testid="timezone">{locale.timezone}</span>
          <button onClick={() => setTimezone('America/Los_Angeles')}>Los Angeles</button>
          <button onClick={() => setTimezone('Not/A_Timezone')}>Invalid timezone</button>
        </>
      )
    }

    render(<LocaleProvider><TimezoneProbe /></LocaleProvider>)
    await user.click(screen.getByRole('button', { name: 'Los Angeles' }))

    expect(screen.getByTestId('timezone')).toHaveTextContent('America/Los_Angeles')
    expect(getActiveTimeZone()).toBe('America/Los_Angeles')
    expect(JSON.parse(window.localStorage.getItem('avenize.locale') || '{}').timezone).toBe('America/Los_Angeles')
    const instant = new Date('2026-11-06T00:30:00.000Z')
    expect(formatDate(instant)).toBe(new Intl.DateTimeFormat(getActiveLocale(), { dateStyle: 'medium', timeZone: 'America/Los_Angeles' }).format(instant))
    const dateOnlyInstant = new Date('2026-11-06T12:00:00.000Z')
    expect(formatDate('2026-11-06')).toBe(new Intl.DateTimeFormat(getActiveLocale(), { year: 'numeric', month: 'short', day: 'numeric', timeZone: 'UTC' }).format(dateOnlyInstant))

    await user.click(screen.getByRole('button', { name: 'Invalid timezone' }))
    expect(screen.getByTestId('timezone')).toHaveTextContent('America/Los_Angeles')
  })

  it('uses a supported browser locale and system timezone for a new workspace', () => {
    Object.defineProperty(window.navigator, 'language', { configurable: true, value: 'fr-CA' })
    render(<LocaleProvider><Probe /></LocaleProvider>)

    expect(screen.getByTestId('language')).toHaveTextContent('fr')
    expect(document.documentElement.lang).toBe('fr-CA')
    expect(screen.getByTestId('timezone')).toHaveTextContent(Intl.DateTimeFormat().resolvedOptions().timeZone)
  })

  it('falls back to the browser timezone when persisted data is invalid', () => {
    window.localStorage.setItem('avenize.locale', JSON.stringify({ language: 'en', timezone: 'Not/A_Timezone' }))
    render(<LocaleProvider><Probe /></LocaleProvider>)

    const browserTimeZone = Intl.DateTimeFormat().resolvedOptions().timeZone
    expect(screen.getByTestId('timezone')).toHaveTextContent(browserTimeZone)
    expect(getActiveTimeZone()).toBe(browserTimeZone)
  })

  it('restores a persisted supported language', () => {
    window.localStorage.setItem('avenize.locale', JSON.stringify({ language: 'ar' }))

    render(
      <LocaleProvider>
        <Probe />
      </LocaleProvider>,
    )

    expect(screen.getByTestId('language')).toHaveTextContent('ar')
    expect(document.documentElement.lang).toBe('ar-SA')
    expect(document.documentElement.dir).toBe('rtl')
    expect(getActiveLocale()).toBe('ar-SA')
  })

  it('rejects unsupported language codes without changing the active locale', async () => {
    function InvalidProbe() {
      const { locale, setLanguage } = useLocale()
      return (
        <>
          <span data-testid="language">{locale.language}</span>
          <button onClick={() => setLanguage('de')}>Invalid</button>
        </>
      )
    }

    const user = userEvent.setup()
    render(
      <LocaleProvider>
        <InvalidProbe />
      </LocaleProvider>,
    )

    await user.click(screen.getByRole('button', { name: 'Invalid' }))
    expect(screen.getByTestId('language')).toHaveTextContent('en')
  })

  it('does not expose planned languages before their catalogs are live', async () => {
    function PlannedProbe() {
      const { locale, setLanguage } = useLocale()
      return <><span data-testid="language">{locale.language}</span><button onClick={() => setLanguage('de')}>German</button></>
    }
    const user = userEvent.setup()
    render(<LocaleProvider><PlannedProbe /></LocaleProvider>)
    await user.click(screen.getByRole('button', { name: 'German' }))
    expect(screen.getByTestId('language')).toHaveTextContent('en')
  })
})


describe('global currency readiness catalog', () => {
  it('offers a broad global set and unique ISO currency codes', () => {
    const codes = CURRENCY_CATALOG.map((currency) => currency.code)
    expect(CURRENCY_CATALOG.length).toBeGreaterThanOrEqual(40)
    expect(new Set(codes).size).toBe(codes.length)
    for (const code of ['NGN', 'USD', 'EUR', 'GBP', 'CAD', 'AUD', 'JPY', 'INR', 'ZAR']) {
      expect(codes).toContain(code)
    }
  })
})

describe('global language readiness registry', () => {
  it('maintains the 40-language target while exposing only complete live catalogs', () => {
    const codes = GLOBAL_LANGUAGE_REGISTRY.map((language) => language.code)
    expect(GLOBAL_LANGUAGE_REGISTRY).toHaveLength(GLOBAL_LANGUAGE_TARGET)
    expect(GLOBAL_LANGUAGE_TARGET).toBe(40)
    expect(new Set(codes).size).toBe(GLOBAL_LANGUAGE_TARGET)
    expect(LIVE_LANGUAGE_CODES.length + PLANNED_LANGUAGE_CODES.length).toBe(GLOBAL_LANGUAGE_TARGET)
    expect(LANGUAGES.map((language) => language.code)).toEqual(LIVE_LANGUAGE_CODES)
  })
})

describe('live catalog coverage', () => {
  it('has a complete catalog for every exposed language', () => {
    const coverage = getLiveTranslationCoverage()
    expect(coverage.length).toBeGreaterThan(0)
    for (const item of coverage) {
      expect(item.missing, item.languageCode).toEqual([])
      expect(item.translated).toBe(item.total)
    }
  })
})
