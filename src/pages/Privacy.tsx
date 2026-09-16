import { Link } from 'react-router-dom'
import { ArrowLeft, Shield, Lock, Eye, FileText } from 'lucide-react'

export default function Privacy() {
  return (
    <div className="min-h-screen bg-[#F8F9FA]">
      <header className="bg-white border-b border-black/5 sticky top-0 z-10">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2 text-black hover:text-[var(--av-primary)] transition"><ArrowLeft size={20} /><span className="font-medium">Back</span></Link>
          <h1 className="text-lg font-semibold text-black">Privacy Policy</h1><div className="w-20" />
        </div>
      </header>
      <main className="max-w-4xl mx-auto px-4 py-12">
        <div className="bg-white rounded-2xl border border-black/5 p-8 md:p-12">
          <div className="text-center mb-10"><div className="inline-flex items-center justify-center w-16 h-16 bg-[var(--av-primary-soft)] rounded-full mb-4"><Shield className="w-8 h-8 text-[var(--av-primary)]" /></div><h1 className="text-3xl font-bold text-black mb-2">Avenize Privacy Policy</h1><p className="text-black/60">Version 1.0 · Effective September 17, 2026</p></div>
          <div className="grid md:grid-cols-3 gap-4 mb-10">
            <div className="bg-[var(--av-success-soft)] rounded-xl p-4"><Lock className="w-6 h-6 text-[var(--av-success)] mb-2" /><h3 className="font-semibold">Security by design</h3><p className="text-sm text-black/60 mt-1">Access controls, tenant isolation, audit evidence and secure credential handling are part of the platform.</p></div>
            <div className="bg-[var(--av-primary-soft)] rounded-xl p-4"><Eye className="w-6 h-6 text-[var(--av-primary)] mb-2" /><h3 className="font-semibold">No data-sale business model</h3><p className="text-sm text-black/60 mt-1">Avenize does not operate by selling customer personal information.</p></div>
            <div className="bg-black/[0.03] rounded-xl p-4"><FileText className="w-6 h-6 text-black/60 mb-2" /><h3 className="font-semibold">Data rights</h3><p className="text-sm text-black/60 mt-1">Access, export, correction, objection, restriction, portability and deletion requests are supported subject to lawful exceptions.</p></div>
          </div>
          <div className="prose prose-slate max-w-none space-y-7">
            <section><h2>1. What we collect</h2><p>Avenize processes information needed to operate a business platform, including account and identity information, organization and workspace information, CRM and sales records, operational and project data, financial records, HR information supplied by customers, documents, communications, support information, security telemetry and device/application information.</p></section>
            <section><h2>2. How we use information</h2><p>We use information to provide and secure the service, authenticate users, enforce permissions, process requested transactions, provide support, operate integrations, prevent abuse and fraud, maintain reliability, and provide optional analytics or marketing where permitted and consented.</p></section>
            <section><h2>3. Customer business data</h2><p>Organizations may enter information about employees, customers, vendors and other people. Depending on the relationship and jurisdiction, the organization may be the controller/business and Avenize may act as processor/service provider. Customers are responsible for lawful collection, notices, permissions and instructions.</p></section>
            <section><h2>4. Third parties and AI</h2><p>Avenize uses service providers required to host, secure, communicate, process payments and operate requested functionality. The current material subprocessor register is available in the Legal & Privacy Center. If a feature sends personal data to a third-party AI service, Avenize will disclose the relevant processing and obtain consent where required before that sharing.</p></section>
            <section><h2>5. Permissions</h2><p>Camera, microphone, location, photos, notifications and other device permissions are requested only when needed for a feature. Where practical, users are given an alternative when a permission is declined.</p></section>
            <section><h2>6. Retention and deletion</h2><p>We retain information only as needed for service delivery, security, contractual obligations and legal requirements. Account deletion removes personal account data that Avenize is not legally required to retain. Organization-owned records, accounting records, security evidence and records subject to legal hold may have different retention requirements.</p></section>
            <section><h2>7. Your rights</h2><p>Depending on applicable law, you may request access, export, correction, restriction, objection, portability or erasure. Signed-in users can initiate account deletion in the app. Requests can also be directed to privacy@avenize.com.</p></section>
            <section><h2>8. International processing</h2><p>Avenize may process information in countries other than the user's country. Where required, applicable contractual or legal transfer mechanisms and safeguards are used.</p></section>
            <section><h2>9. Children</h2><p>Avenize is a business platform and is not directed to children. We do not knowingly collect children's personal information for purposes unrelated to the business services.</p></section>
            <section><h2>10. Changes</h2><p>Material policy changes are versioned and may require renewed acceptance where appropriate. Historical acceptance evidence is retained for accountability.</p></section>
            <section><h2>11. Contact</h2><p>Privacy requests: <a href="mailto:privacy@avenize.com" className="text-[var(--av-primary)] hover:underline">privacy@avenize.com</a>. Legal matters: <a href="mailto:legal@avenize.com" className="text-[var(--av-primary)] hover:underline">legal@avenize.com</a>.</p></section>
          </div>
        </div>
        <div className="mt-8 flex flex-wrap justify-center gap-6 text-sm"><Link to="/terms" className="text-black hover:text-[var(--av-primary)]">Terms</Link><Link to="/cookies" className="text-black hover:text-[var(--av-primary)]">Cookies</Link><Link to="/legal" className="text-black hover:text-[var(--av-primary)]">Legal Center</Link><Link to="/contact" className="text-black hover:text-[var(--av-primary)]">Contact</Link></div>
      </main>
    </div>
  )
}
