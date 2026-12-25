import { Link } from 'react-router-dom'
import { ArrowLeft, Shield, Lock, Eye, FileText } from 'lucide-react'

export default function Privacy() {
  return (
    <div className="min-h-screen bg-[#F5F1E6]">
      {/* Header */}
      <header className="bg-white border-b border-black/5 sticky top-0 z-10">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2 text-black hover:text-[var(--av-primary)] transition">
            <ArrowLeft size={20} />
            <span className="font-medium">Back</span>
          </Link>
          <h1 className="text-lg font-semibold text-black">Privacy Policy</h1>
          <div className="w-20"></div>
        </div>
      </header>

      {/* Content */}
      <main className="max-w-4xl mx-auto px-4 py-12">
        <div className="bg-white rounded-2xl border border-black/5 p-8 md:p-12">
          {/* Title */}
          <div className="text-center mb-12">
            <div className="inline-flex items-center justify-center w-16 h-16 bg-[var(--av-primary)]/10 rounded-full mb-4">
              <Shield className="w-8 h-8 text-[var(--av-primary)]" />
            </div>
            <h1 className="text-3xl font-bold text-black mb-2">Privacy Policy</h1>
            <p className="text-black">Last updated: December 25, 2026</p>
          </div>

          {/* Legal review notice */}
          <div className="mb-8 rounded-xl border border-[var(--av-warning)]/30 bg-[var(--av-warning-soft)] p-4 text-sm text-amber-900">
            <strong>Legal review pending:</strong> This policy is an implementation draft, not a final legal opinion. Avenize must confirm its contracting entity, applicable jurisdictions, data-residency details, retention schedule and monitored privacy contact before paid subscriptions are enabled.
          </div>

          {/* Quick Summary */}
          <div className="grid md:grid-cols-3 gap-4 mb-12">
            <div className="bg-[var(--av-success-soft)] rounded-xl p-4 text-center">
              <Lock className="w-6 h-6 text-[var(--av-success)] mx-auto mb-2" />
              <h3 className="font-semibold text-green-800">Security Measures</h3>
              <p className="text-sm text-[var(--av-success)] mt-1">Safeguards are designed to protect information</p>
            </div>
            <div className="bg-[var(--av-primary-soft)] rounded-xl p-4 text-center">
              <Eye className="w-6 h-6 text-[var(--av-primary)] mx-auto mb-2" />
              <h3 className="font-semibold text-[var(--av-primary)]">Information Sharing</h3>
              <p className="text-sm text-[var(--av-primary)] mt-1">See how service providers may be involved</p>
            </div>
            <div className="bg-[var(--av-primary-soft)] rounded-xl p-4 text-center">
              <FileText className="w-6 h-6 text-[var(--av-primary)] mx-auto mb-2" />
              <h3 className="font-semibold text-[var(--av-primary)]">Privacy Rights</h3>
              <p className="text-sm text-[var(--av-primary)] mt-1">Rights depend on your location and applicable law</p>
            </div>
          </div>

          {/* Sections */}
          <div className="prose prose-slate max-w-none space-y-8">
            <section>
              <h2>1. Information We Collect</h2>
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
                We use cookies and similar tracking technologies to:
              </p>
              <ul>
                <li>Remember your preferences and settings</li>
                <li>Understand how you use our platform</li>
                <li>Deliver marketing communications or advertising only where permitted and after any required consent</li>
                <li>Improve our services</li>
              </ul>
              <p>
                You can control cookies through your browser settings. Disabling cookies may affect functionality.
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
                You can start an account-deletion request through our public, email-verified process at <a href="https://avenize.com/delete-account.html">avenize.com/delete-account.html</a>. Submitting a request does not immediately erase data; it is reviewed for identity, business ownership, lawful retention and legal holds. A monitored contact channel for other privacy requests has not yet been verified. Do not send personal, confidential, or security-sensitive information to an unverified address.
              </p>
            </section>

            <section>
              <h2>7. Data Retention</h2>
              <p>
                We retain information for as long as needed to provide the service and for applicable legal, accounting, security and fraud-prevention purposes. You can initiate an account-deletion request at <a href="https://avenize.com/delete-account.html">avenize.com/delete-account.html</a>. A request is not an immediate deletion: we review account identity, ownership transfers, retention duties and legal holds. Organization-owned financial and audit records may be retained where required or permitted by law.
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
          <Link to="/terms" className="text-black hover:text-black">Terms of Service</Link>
          <Link to="/cookies" className="text-black hover:text-black">Cookie Policy</Link>
          <Link to="/contact" className="text-black hover:text-black">Contact Us</Link>
          <Link to="/signup" className="text-black hover:text-black">Sign Up</Link>
        </div>
      </main>
    </div>
  )
}
