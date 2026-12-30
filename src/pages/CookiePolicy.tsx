import { Link } from 'react-router-dom'
import { ArrowLeft, Cookie, Settings } from 'lucide-react'

export default function CookiePolicy() {
  return (
    <div className="min-h-screen bg-[var(--av-color-parchment)]">
      {/* Header */}
      <header className="bg-[var(--av-color-parchment)] border-b border-[var(--av-color-slate)]/20 sticky top-0 z-10">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2 text-[var(--av-color-obsidian)] hover:text-[var(--av-color-forest)] transition">
            <ArrowLeft size={20} />
            <span className="font-medium">Back</span>
          </Link>
          <span className="text-lg font-semibold text-[var(--av-color-obsidian)]">Cookie Policy</span>
          <div className="w-20"></div>
        </div>
      </header>

      {/* Content */}
      <main id="cookie-policy-content" aria-labelledby="cookie-policy-title" className="max-w-4xl mx-auto px-4 py-12">
        <div className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-8 md:p-12">
          {/* Title */}
          <div className="text-center mb-12">
            <div className="inline-flex items-center justify-center w-16 h-16 bg-[var(--av-color-solar-gold)]/15 rounded-full mb-4">
              <Cookie className="w-8 h-8 text-[var(--av-color-solar-gold)]" />
            </div>
            <h1 id="cookie-policy-title" className="text-3xl font-[var(--av-font-display)] font-semibold text-[var(--av-color-obsidian)] mb-2">Cookie Policy</h1>
            <p className="text-[var(--av-color-obsidian)]">Last updated: December 29, 2026</p>
          </div>

          {/* Quick Summary */}
          <div className="bg-[var(--av-primary-soft)] rounded-xl p-4 mb-8">
            <p className="text-[var(--av-color-slate)] text-sm">
              <strong>TL;DR:</strong> We use essential storage for the service and, when you consent, analytics and marketing technologies. You can manage your preferences below.
            </p>
          </div>

          <p className="text-sm text-[var(--av-color-slate)] mb-8">
            This Cookie Policy applies to the Avenize website and service operated by RIVER WAY'S ENTERPRISE, a Business Name registered in Nigeria, trading as Avenize. Avenize is not a separate incorporated company.
          </p>

          {/* Sections */}
          <div className="prose prose-slate max-w-none space-y-8">
            <section>
              <h2>1. What Are Cookies?</h2>
              <p>
                Cookies are small text files stored on your device when you visit a website. They help websites remember your preferences, login status, and browsing behavior.
              </p>
            </section>

            <section>
              <h2>2. Consent Categories and Technologies</h2>
              <p>
                The Avenize preference panel separates essential, analytics, marketing and
                functional choices. Essential storage is always enabled. Analytics and
                marketing are off by default and are enabled only when you make the
                corresponding choice. The functional preference is recorded by the panel;
                this statement does not mean that a separate optional functional-cookie
                provider is currently active.
              </p>
              <ul>
                <li><strong>Essential:</strong> Required service storage and security-related operation. This category cannot be switched off in the preference panel.</li>
                <li><strong>Analytics:</strong> Allows the configured Google Tag Manager container and analytics tags to load after analytics consent.</li>
                <li><strong>Marketing:</strong> Controls advertising-consent signals. Marketing tags, including Meta Pixel where configured for a deployment, must also respect this choice.</li>
                <li><strong>Functional:</strong> A preference recorded by the consent panel. The specific optional technologies, if any, must be identified before being described as active.</li>
              </ul>
              <p>
                A consent category is not a complete inventory of individual cookies or
                browser-storage keys. The technologies actually used can vary by deployment
                and by the services a visitor uses.
              </p>
            </section>

            <section>
              <h2>3. Third-Party Cookies</h2>
              <p>We use services from third parties that may set their own cookies:</p>
              <ul>
                <li><strong>Google Analytics 4:</strong> Website analytics and performance measurement, consent-gated.</li>
                <li><strong>Cloudflare:</strong> Edge hosting, delivery and security controls for the web application.</li>
                <li><strong>Supabase:</strong> Authentication, database and file storage.</li>
                <li><strong>Resend:</strong> Transactional email delivery.</li>
                <li><strong>Google Tag Manager:</strong> Consent-gated tag delivery for configured analytics technologies.</li>
                <li><strong>Microsoft Clarity:</strong> Session/interaction analytics only when configured through the consent-gated tag container and analytics consent is granted.</li>
                <li><strong>Meta Pixel:</strong> Marketing-funnel measurement, only when a deployment has a Meta Pixel ID configured and the relevant consent is granted.</li>
                <li><strong>Sentry:</strong> Error monitoring, only when enabled for the deployment.</li>
              </ul>
              <p>
                These third parties have their own privacy policies and cookie policies. We recommend reviewing their policies for more information.
              </p>
            </section>

            <section>
              <h2>4. Cookie and Storage Duration</h2>
              <p>
                We do not state one retention period for all cookies or browser storage.
                Duration depends on the specific technology, its configuration and the
                provider's expiry settings. You can clear site data through your browser;
                doing so may reset preferences or sign you out. Provider-specific durations
                should be confirmed against the actual deployed tags and storage inventory
                before a fixed period is published.
              </p>
            </section>

            <section>
              <h2>5. Managing Your Cookie Preferences</h2>
              <p>
                You can manage your cookie preferences in multiple ways:
              </p>
              
              <h3>Browser Settings</h3>
              <p>
                Most browsers allow you to:
              </p>
              <ul>
                <li>View what cookies are stored</li>
                <li>Delete specific or all cookies</li>
                <li>Block cookies from all or certain sites</li>
                <li>Block third-party cookies</li>
                <li>Clear all cookies when you close the browser</li>
              </ul>
              <p className="text-sm text-[var(--av-color-obsidian)]">
                Note: Blocking essential cookies may affect website functionality.
              </p>

              <h3>Cookie Consent Banner</h3>
              <p>
                When you first visit our website, you can accept or customize your cookie preferences through our consent banner.
              </p>

              <h3>Privacy Settings</h3>
              <p>
                You can change or withdraw your cookie consent at any time — including after you
                have already accepted. Use the button below to reopen your cookie preferences.
              </p>
              <button
                type="button"
                onClick={() => window.dispatchEvent(new CustomEvent('avenize:open-cookie-preferences'))}
                className="mt-3 rounded-lg bg-[var(--av-color-forest)] px-4 py-2 text-sm font-medium text-[var(--av-color-parchment)] hover:bg-[var(--av-primary-hover)]"
              >
                Manage cookie preferences
              </button>
            </section>

            <section>
              <h2>6. Updates to This Policy</h2>
              <p>
                We may update this Cookie Policy periodically. Changes will be posted on this page with an updated revision date.
              </p>
            </section>

            <section>
              <h2>7. Contact Us</h2>
              <p>
                The official privacy contact channel for RIVER WAY'S ENTERPRISE, trading as Avenize, has not yet been verified. Do not send personal or sensitive information to an unverified address. You can manage or withdraw cookie preferences using the control above; privacy-contact readiness remains open until a monitored channel is published and tested.
              </p>
            </section>
          </div>
        </div>

        {/* Actions */}
        <div className="mt-8 flex flex-col sm:flex-row gap-4 justify-center">
          <Link
            to="/privacy"
            className="inline-flex items-center justify-center gap-2 px-6 py-3 bg-[var(--av-color-parchment)] border border-[var(--av-color-slate)]/20 text-[var(--av-color-obsidian)] rounded-xl font-medium hover:bg-black/10 transition"
          >
            <Settings size={18} />
            Privacy Policy
          </Link>
          <Link
            to="/contact"
            className="inline-flex items-center justify-center gap-2 px-6 py-3 bg-[var(--av-color-obsidian)] text-[var(--av-color-parchment)] rounded-xl font-medium hover:bg-black/90 transition"
          >
            Contact Us
          </Link>
        </div>

        {/* Footer Links */}
        <div className="mt-8 flex flex-wrap justify-center gap-6 text-sm">
          <Link to="/terms" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Terms of Service</Link>
          <Link to="/privacy" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Privacy Policy</Link>
          <Link to="/contact" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Contact Us</Link>
        </div>
      </main>
    </div>
  )
}
