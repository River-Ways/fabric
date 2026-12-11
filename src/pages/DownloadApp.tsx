import { AvenizeMark } from '../components/AvenizeMark'
import { ArrowRight, Download, Laptop, Smartphone, ShieldCheck } from 'lucide-react'

const APP_URL = 'https://app.avenize.com'

export default function DownloadApp() {
  return (
    <main className="min-h-screen bg-[var(--av-surface)] text-[var(--av-text)]">
      <header className="border-b border-[var(--av-border)]">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-5 py-5">
          <a href="https://avenize.com/" className="flex items-center gap-3" aria-label="Avenize home">
            <AvenizeMark size={34} aria-label="Avenize" />
            <span className="text-sm font-semibold tracking-[0.18em]">AVENIZE</span>
          </a>
          <a href={APP_URL} className="inline-flex items-center gap-2 rounded-full bg-[var(--av-primary)] px-5 py-2.5 text-sm font-semibold text-white">
            Open Avenize <ArrowRight size={16} />
          </a>
        </div>
      </header>

      <section className="mx-auto max-w-6xl px-5 py-16 sm:py-24">
        <div className="max-w-3xl">
          <p className="text-xs font-semibold uppercase tracking-[0.22em] text-[var(--av-primary)]">Avenize on every screen</p>
          <h1 className="mt-5 text-4xl font-semibold leading-tight tracking-tight sm:text-6xl">
            Your business, wherever work happens.
          </h1>
          <p className="mt-6 max-w-2xl text-lg leading-relaxed text-[var(--av-text-muted)]">
            Use Avenize on your phone, tablet or laptop. Install the app experience from your browser and keep it close to the work.
          </p>
          <a href={APP_URL} className="mt-8 inline-flex items-center gap-3 rounded-full bg-[var(--av-primary)] px-7 py-3.5 font-semibold text-white">
            Open Avenize to install <Download size={18} />
          </a>
          <p className="mt-4 text-sm text-[var(--av-text-muted)]">
            Avenize is currently distributed as an installable web app. Native App Store and Google Play packages are not yet published.
          </p>
        </div>

        <div className="mt-16 grid gap-5 md:grid-cols-3">
          <article className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-raised)] p-6">
            <Smartphone size={26} className="text-[var(--av-primary)]" aria-hidden="true" />
            <h2 className="mt-5 text-xl font-semibold">Android</h2>
            <ol className="mt-4 list-decimal space-y-2 pl-5 text-sm leading-relaxed text-[var(--av-text-muted)]">
              <li>Open Avenize in Chrome.</li>
              <li>Sign in to your workspace.</li>
              <li>Open the browser menu and choose Install app or Add to Home screen.</li>
            </ol>
          </article>
          <article className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-raised)] p-6">
            <Smartphone size={26} className="text-[var(--av-primary)]" aria-hidden="true" />
            <h2 className="mt-5 text-xl font-semibold">iPhone and iPad</h2>
            <ol className="mt-4 list-decimal space-y-2 pl-5 text-sm leading-relaxed text-[var(--av-text-muted)]">
              <li>Open Avenize in Safari.</li>
              <li>Tap Share.</li>
              <li>Choose Add to Home Screen and confirm.</li>
            </ol>
          </article>
          <article className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-raised)] p-6">
            <Laptop size={26} className="text-[var(--av-primary)]" aria-hidden="true" />
            <h2 className="mt-5 text-xl font-semibold">Windows, Mac and Linux</h2>
            <ol className="mt-4 list-decimal space-y-2 pl-5 text-sm leading-relaxed text-[var(--av-text-muted)]">
              <li>Open Avenize in Chrome or Edge.</li>
              <li>Use the install icon in the address bar, or the browser menu.</li>
              <li>Launch Avenize from your desktop or applications menu.</li>
            </ol>
          </article>
        </div>

        <div className="mt-8 flex items-start gap-3 rounded-2xl border border-[var(--av-border)] p-5 text-sm text-[var(--av-text-muted)]">
          <ShieldCheck size={20} className="mt-0.5 shrink-0 text-[var(--av-primary)]" aria-hidden="true" />
          <p>Install from the official Avenize app address only: <a className="font-semibold text-[var(--av-text)] underline" href={APP_URL}>app.avenize.com</a>. Your browser may offer different installation wording depending on its version and device.</p>
        </div>
      </section>
    </main>
  )
}
