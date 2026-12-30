import { Link } from 'react-router-dom'
import { ArrowLeft, Shield, Lock, Eye, FileText } from 'lucide-react'

export default function Privacy() {
  return (
    <div className="min-h-screen bg-[var(--av-color-parchment)]">
      {/* Header */}
      <header className="bg-[var(--av-color-parchment)] border-b border-[var(--av-color-slate)]/20 sticky top-0 z-10">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2 text-[var(--av-color-obsidian)] hover:text-[var(--av-color-forest)] transition">
            <ArrowLeft size={20} />
            <span className="font-medium">Back</span>
          </Link>
          <span className="text-lg font-semibold text-[var(--av-color-obsidian)]">Privacy Policy</span>
          <div className="w-20"></div>
        </div>
      </header>

      {/* Content */}
      <main id="privacy-content" aria-labelledby="privacy-title" className="max-w-4xl mx-auto px-4 py-12">
        <div className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-8 md:p-12">
          {/* Title */}
          <div className="text-center mb-12">
            <div className="inline-flex items-center justify-center w-16 h-16 bg-[var(--av-color-forest)]/10 rounded-full mb-4">
              <Shield className="w-8 h-8 text-[var(--av-color-forest)]" />
            </div>
            <h1 id="privacy-title" className="text-3xl font-[var(--av-font-display)] font-semibold text-[var(--av-color-obsidian)] mb-2">Privacy Policy</h1>
            <p className="text-[var(--av-color-obsidian)]">Last updated: December 29, 2026</p>
          </div>

          {/* Quick Summary */}
          <div className="grid md:grid-cols-3 gap-4 mb-12">
            <div className="bg-[var(--av-color-electric-emerald)]/10 rounded-xl p-4 text-center">
              <Lock className="w-6 h-6 text-[var(--av-color-electric-emerald)] mx-auto mb-2" />
              <p className="font-semibold text-[var(--av-color-electric-emerald)]">Security Measures</p>
              <p className="text-sm text-[var(--av-color-electric-emerald)] mt-1">Safeguards are designed to protect information</p>
            </div>
            <div className="bg-[var(--av-primary-soft)] rounded-xl p-4 text-center">
              <Eye className="w-6 h-6 text-[var(--av-color-forest)] mx-auto mb-2" />
              <p className="font-semibold text-[var(--av-color-forest)]">Information Sharing</p>
              <p className="text-sm text-[var(--av-color-forest)] mt-1">See how service providers may be involved</p>
            </div>
            <div className="bg-[var(--av-primary-soft)] rounded-xl p-4 text-center">
              <FileText className="w-6 h-6 text-[var(--av-color-forest)] mx-auto mb-2" />
              <p className="font-semibold text-[var(--av-color-forest)]">Privacy Rights</p>
              <p className="text-sm text-[var(--av-color-forest)] mt-1">Rights depend on your location and applicable law</p>
            </div>
          </div>

          {/* Sections */}
          <div className="prose prose-slate max-w-none space-y-8">
            <section>
              <h2>1. Information We Collect</h2>
              <p>
                This Service is operated by RIVER WAY'S ENTERPRISE, a Business Name registered in Nigeria, trading as Avenize. Avenize is the product and service name, not a separate incorporated company. The role of RIVER WAY'S ENTERPRISE for a particular processing activity depends on the purpose and the applicable customer arrangement.
              </p>
              <p>
                We collect information you provide directly to us, including:
              </p>
              <ul>
                <li><strong>Account Information:</strong> Name, email address, phone number, company name, and profile picture when you sign up</li>
                <li><strong>Business Data:</strong> Customer records, deals, invoices, projects, tasks, and other business information you choose to store</li>
                <li><strong>Usage Information:</strong> How you interact with our platform, features you use, and time spent</li>
                <li><strong>Device Information:</strong> Browser type, operating system, and device identifiers</li>
              </ul>
            </section>

            <section>
              <h2>2. How We Use Your Information</h2>
              <p>We use the information we collect to:</p>
              <ul>
                <li>Provide, maintain, and improve our services</li>
                <li>Process transactions and send related information</li>
                <li>Send technical notices, updates, and support messages</li>
                <li>Respond to your comments, questions, and requests</li>
                <li>Monitor and analyze trends, usage, and activities</li>
                <li>Detect, investigate, and prevent fraudulent or unauthorized activities</li>
              </ul>
            </section>

            <section>
              <h2>3. Information Sharing</h2>
              <p>
                We may share personal information with third parties in the following circumstances:
              </p>
              <ul>
                <li><strong>With Your Consent:</strong> When you have given explicit permission</li>
                <li><strong>Service Providers:</strong> Trusted third parties who assist in operating our platform (hosting, analytics, payment processing)</li>
                <li><strong>Legal Requirements:</strong> When required by law, court order, or governmental regulation</li>
                <li><strong>Business Transfers:</strong> In connection with a merger, acquisition, or sale of assets</li>
              </ul>
            </section>

            <section>
              <h2>4. Data Security</h2>
              <p>
                We use technical and organizational measures intended to protect information. Specific technical controls, independent assessments, and certifications should be described only where they have been verified for the relevant service and environment.
              </p>
            </section>

            <section>
              <h2>5. Cookies and Tracking</h2>
              <p>
                Essential storage supports the operation and security of the Service.
                Optional analytics and marketing technologies are controlled through the
                cookie preference panel and are not enabled merely because you visit the
                site. Analytics technologies are loaded only after analytics consent.
                The Meta Pixel is used only when a pixel is configured for the deployment
                and marketing consent is recorded. The specific technologies available can
                vary by deployment.
              </p>
              <p>
                You can change or withdraw optional consent at any time using the
                <Link to="/cookies" className="underline"> Cookie Policy and preference controls</Link>.
                You can also clear site data through your browser settings; doing so may
                reset your preferences or sign you out.
              </p>
            </section>

            <section>
              <h2>6. Your Rights (GDPR & CCPA)</h2>
              <p>
                Depending on your location, you may have the right to:
              </p>
              <ul>
                <li><strong>Access:</strong> Request a copy of your personal data</li>
                <li><strong>Correction:</strong> Request correction of inaccurate data</li>
                <li><strong>Deletion:</strong> Request deletion of your data</li>
                <li><strong>Portability:</strong> Receive your data in a portable format</li>
                <li><strong>Object:</strong> Object to certain processing activities</li>
                <li><strong>Restrict:</strong> Request restricted processing</li>
              </ul>
              <p>
                A monitored privacy-request channel has not yet been verified. Do not send personal, confidential, or security-sensitive information to an unverified address. RIVER WAY'S ENTERPRISE, trading as Avenize, must publish and test an official privacy contact and request-handling process before paid subscriptions are enabled.
              </p>
            </section>

            <section>
              <h2>7. Data Retention</h2>
              <p>
                We retain your information for as long as your account is active or as needed to provide services. You may request deletion of your data at any time. We may retain certain information for legal, compliance, or fraud prevention purposes.
              </p>
            </section>

            <section>
              <h2>8. Children's Privacy</h2>
              <p>
                Our services are not directed to individuals under 18 years of age. We do not knowingly collect personal information from children. If you believe we have collected information from a child, please contact us immediately.
              </p>
            </section>

            <section>
              <h2>9. International Transfers</h2>
              <p>
                Your information may be transferred to and processed in countries other than your country of residence. The safeguards applicable to a particular transfer depend on the destination, recipient, and applicable law. The official privacy contact channel has not yet been verified, so transfer-specific requests cannot yet be submitted through a confirmed channel.
              </p>
            </section>

            <section>
              <h2>10. Changes to This Policy</h2>
              <p>
                We may update this Privacy Policy from time to time. We will notify you of any material changes by posting the new policy on this page and updating the "Last updated" date. Your continued use of our services after changes constitutes acceptance of the updated policy.
              </p>
            </section>

            <section>
              <h2>11. Contact Us</h2>
              <p>
                The official privacy contact channel has not yet been verified. A monitored address and a tested process for receiving, tracking, and fulfilling privacy requests must be published before paid subscriptions are enabled.
              </p>
            </section>
          </div>
        </div>

        {/* Footer Links */}
        <div className="mt-8 flex flex-wrap justify-center gap-6 text-sm">
          <Link to="/terms" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Terms of Service</Link>
          <Link to="/cookies" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Cookie Policy</Link>
          <Link to="/contact" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Contact Us</Link>
          <Link to="/signup" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Sign Up</Link>
        </div>
      </main>
    </div>
  )
}
