import { Link } from 'react-router-dom'
import { ArrowLeft, AlertTriangle, Scale } from 'lucide-react'

export default function Terms() {
  return (
    <div className="min-h-screen bg-[var(--av-color-parchment)]">
      {/* Header */}
      <header className="bg-[var(--av-color-parchment)] border-b border-[var(--av-color-slate)]/20 sticky top-0 z-10">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2 text-[var(--av-color-obsidian)] hover:text-[var(--av-color-forest)] transition">
            <ArrowLeft size={20} />
            <span className="font-medium">Back</span>
          </Link>
          <span className="text-lg font-semibold text-[var(--av-color-obsidian)]">Terms of Service</span>
          <div className="w-20"></div>
        </div>
      </header>

      {/* Content */}
      <main className="max-w-4xl mx-auto px-4 py-12">
        <div className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-8 md:p-12">
          {/* Title */}
          <div className="text-center mb-12">
            <div className="inline-flex items-center justify-center w-16 h-16 bg-[var(--av-color-forest)]/10 rounded-full mb-4">
              <Scale className="w-8 h-8 text-[var(--av-color-forest)]" />
            </div>
            <h1 className="text-3xl font-[var(--av-font-display)] font-semibold text-[var(--av-color-obsidian)] mb-2">Terms of Service</h1>
            <p className="text-[var(--av-color-obsidian)]">Last updated: August 3, 2026</p>
          </div>

          {/* Important Notice */}
          <div className="bg-[var(--av-warning-soft)] border border-[var(--av-color-solar-gold)]/30 rounded-xl p-4 mb-8 flex items-start gap-3">
            <AlertTriangle className="w-5 h-5 text-[var(--av-color-solar-gold)] shrink-0 mt-0.5" />
            <p className="text-sm text-[var(--av-color-slate)]">
              <strong>Legal review pending:</strong> This notice is not final. Avenize must confirm its contracting entity, governing law, and verified legal contact channel before enabling paid subscriptions. Do not rely on this page as a final statement of those details.
            </p>
          </div>

          {/* Sections */}
          <div className="prose prose-slate max-w-none space-y-8">
            <section>
              <h2>1. Acceptance of Terms</h2>
              <p>
                By accessing and using Avenize ("the Service"), you accept and agree to be bound by the terms and conditions of this agreement. If you do not agree to these terms, you may not use the Service.
              </p>
              <p>
                These Terms of Service ("Terms") apply to all users of Avenize, including but not limited to browsers, customers, merchants, and contributors of content.
              </p>
            </section>

            <section>
              <h2>2. Description of Service</h2>
              <p>
                Avenize is a business management platform that provides:
              </p>
              <ul>
                <li>Customer Relationship Management (CRM)</li>
                <li>Project Management</li>
                <li>Finance and Accounting tools</li>
                <li>Team Collaboration features</li>
                <li>Automation and workflow tools</li>
                <li>Reporting and analytics</li>
              </ul>
              <p>
                We reserve the right to modify, suspend, or discontinue any part of the Service at any time without prior notice.
              </p>
            </section>

            <section>
              <h2>3. User Accounts</h2>
              <p>
                To access certain features, you must create an account. You agree to:
              </p>
              <ul>
                <li>Provide accurate, current, and complete information</li>
                <li>Maintain and update your information to keep it accurate</li>
                <li>Keep your password secure and confidential</li>
                <li>Notify us immediately of any unauthorized access</li>
                <li>Be responsible for all activities under your account</li>
              </ul>
              <p>
                We reserve the right to suspend or terminate accounts that violate these terms or engage in prohibited activities.
              </p>
            </section>

            <section>
              <h2>4. Acceptable Use</h2>
              <p>
                You agree NOT to use the Service to:
              </p>
              <ul>
                <li>Violate any laws, regulations, or third-party rights</li>
                <li>Upload or transmit viruses, malware, or harmful code</li>
                <li>Attempt to gain unauthorized access to any systems</li>
                <li>Interfere with or disrupt the Service or servers</li>
                <li>Collect user information without consent</li>
                <li>Send spam, unsolicited communications, or promotional content</li>
                <li>Impersonate any person or entity</li>
                <li>Engage in any activity that could damage our reputation</li>
              </ul>
            </section>

            <section>
              <h2>5. Data and Content</h2>
              <p>
                <strong>Your Data:</strong> You retain ownership of all data, content, and information you submit to the Service ("User Content"). By submitting User Content, you grant us a license to use, store, and process it to provide the Service.
              </p>
              <p>
                <strong>Backups:</strong> We perform regular backups of your data but cannot guarantee data recovery in all circumstances.
              </p>
              <p>
                <strong>Export:</strong> You can export your data at any time through the Service's export features.
              </p>
            </section>

            <section>
              <h2>6. Intellectual Property</h2>
              <p>
                The Service and its original content, features, and functionality are owned by Avenize and are protected by international copyright, trademark, patent, and other intellectual property laws.
              </p>
              <p>
                You may not copy, modify, distribute, sell, or lease any part of the Service without our written permission.
              </p>
            </section>

            <section>
              <h2>7. Subscription and Payments</h2>
              <p>
                <strong>Free Tier:</strong> We offer a free tier with limited features. Usage beyond these limits requires a paid subscription.
              </p>
              <p>
                <strong>Paid Plans:</strong> Paid subscriptions are billed according to the plan selected. All fees are non-refundable except as required by law.
              </p>
              <p>
                <strong>Billing:</strong> Subscriptions automatically renew unless cancelled before the renewal date. You authorize us to charge the applicable fees to your designated payment method.
              </p>
              <p>
                <strong>Price Changes:</strong> We may change pricing with 30 days notice before the next billing cycle.
              </p>
            </section>

            <section>
              <h2>8. Cancellation and Termination</h2>
              <p>
                You may cancel your subscription at any time through your account settings. Upon cancellation:
              </p>
              <ul>
                <li>Access to paid features is handled according to the plan and cancellation terms applicable to your subscription.</li>
                <li>Data retention and deletion depend on the applicable retention policy, contractual commitments, and legal obligations.</li>
              </ul>
              <p>
                The specific retention period and deletion schedule must be confirmed against the applicable plan, privacy notice, and legal requirements; this page does not promise a universal 30-day deletion period.
              </p>
              <p>
                We reserve the right to terminate or suspend access immediately for violations of these Terms.
              </p>
            </section>

            <section>
              <h2>9. Disclaimer of Warranties</h2>
              <p>
                THE SERVICE IS PROVIDED "AS IS" AND "AS AVAILABLE" WITHOUT WARRANTIES OF ANY KIND. WE DO NOT WARRANT THAT:
              </p>
              <ul>
                <li>The Service will be uninterrupted, secure, or error-free</li>
                <li>The results from using the Service will be accurate or reliable</li>
                <li>The quality of any products, services, or information will meet your expectations</li>
                <li>Any errors in the Service will be corrected</li>
              </ul>
            </section>

            <section>
              <h2>10. Limitation of Liability</h2>
              <p>
                To the maximum extent permitted by law, Avenize shall not be liable for any indirect, incidental, special, consequential, or punitive damages resulting from:
              </p>
              <ul>
                <li>Your use or inability to use the Service</li>
                <li>Any unauthorized access to your data</li>
                <li>Any conduct of third parties on the Service</li>
                <li>Any errors, omissions, or inaccuracies in content</li>
              </ul>
              <p>
                Our total liability shall not exceed the amount paid by you for the Service in the 12 months preceding the claim.
              </p>
            </section>

            <section>
              <h2>11. Indemnification</h2>
              <p>
                You agree to indemnify, defend, and hold harmless Avenize and its affiliates, officers, directors, employees, and agents from any claims, damages, losses, or expenses (including legal fees) arising from:
              </p>
              <ul>
                <li>Your use of the Service</li>
                <li>Your violation of these Terms</li>
                <li>Your violation of any rights of a third party</li>
                <li>Your User Content</li>
              </ul>
            </section>

            <section>
              <h2>12. Modifications to Terms</h2>
              <p>
                We reserve the right to modify these Terms at any time. We will notify you of material changes via email or through the Service. Your continued use after changes constitutes acceptance of the new Terms.
              </p>
            </section>

            <section>
              <h2>13. Governing Law</h2>
              <p>
                The contracting entity and applicable governing law and dispute venue have not yet been confirmed for publication. This section must be completed following confirmation of Avenize's legal entity and qualified legal review. Paid subscriptions must not be enabled while this notice remains incomplete.
              </p>
            </section>

            <section>
              <h2>14. Dispute Resolution</h2>
              <p>
                Before filing a claim, you agree to try to resolve the dispute informally by contacting us. If we cannot resolve the dispute within 60 days, either party may proceed with formal dispute resolution.
              </p>
            </section>

            <section>
              <h2>15. General Information</h2>
              <p>
                <strong>Entire Agreement:</strong> These Terms constitute the entire agreement between you and Avenize regarding your use of the Service.
              </p>
              <p>
                <strong>Severability:</strong> If any provision is found unenforceable, the remaining provisions shall remain in effect.
              </p>
              <p>
                <strong>Waiver:</strong> Our failure to enforce any right shall not constitute a waiver of that right.
              </p>
              <p>
                <strong>Assignment:</strong> We may assign these Terms without notice. You may not assign these Terms without our consent.
              </p>
            </section>

            <section>
              <h2>16. Contact Information</h2>
              <p>
                The official legal contact channel has not yet been verified. Do not send confidential, personal, payment, or security-sensitive information through an unverified address. This section must be completed with a monitored legal contact before paid subscriptions are enabled.
              </p>
            </section>
          </div>
        </div>

        {/* Footer Links */}
        <div className="mt-8 flex flex-wrap justify-center gap-6 text-sm">
          <Link to="/privacy" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Privacy Policy</Link>
          <Link to="/cookies" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Cookie Policy</Link>
          <Link to="/contact" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Contact Us</Link>
          <Link to="/signup" className="text-[var(--av-color-obsidian)] hover:text-[var(--av-color-obsidian)]">Sign Up</Link>
        </div>
      </main>
    </div>
  )
}
