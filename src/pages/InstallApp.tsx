export default function InstallApp() {
  const isIOS = /iPad|iPhone|iPod/.test(navigator.userAgent)
  const isAndroid = /Android/i.test(navigator.userAgent)

  return (
    <main className="min-h-screen bg-[#F5F1E6] px-5 py-12 text-[#101614]">
      <div className="mx-auto max-w-3xl">
        <a href="/" className="text-2xl font-semibold tracking-tight text-[#12372A]">avenize</a>
        <section className="mt-12 rounded-3xl bg-[#12372A] p-7 text-[#F5F1E6] shadow-xl sm:p-10">
          <p className="text-xs font-semibold uppercase tracking-[0.2em] text-[#D9A21B]">Avenize on your phone</p>
          <h1 className="mt-4 max-w-xl text-4xl font-semibold leading-tight">Your business, one tap away.</h1>
          <p className="mt-4 max-w-xl text-base leading-7 text-[#F5F1E6]/80">
            Add Avenize to your home screen and open it in its own app-like window. No Play Store download is required.
          </p>
          <a href="/app" className="mt-7 inline-flex rounded-xl bg-[#F5F1E6] px-5 py-3 font-semibold text-[#12372A] hover:bg-white">
            Open Avenize
          </a>
        </section>

        <section className="mt-8 grid gap-4 sm:grid-cols-2">
          <article className="rounded-2xl border border-[#12372A]/10 bg-white p-6">
            <h2 className="text-lg font-semibold">Android</h2>
            <ol className="mt-3 list-decimal space-y-2 pl-5 text-sm leading-6 text-[#55615C]">
              <li>Open this page in Chrome.</li>
              <li>Tap “Install Avenize” when the prompt appears.</li>
              <li>If it does not appear, open the ⋮ menu and choose “Install app” or “Add to Home screen”.</li>
            </ol>
            {isAndroid && <p className="mt-4 text-sm font-medium text-[#0F7A55]">You're on Android. Chrome is the recommended installation browser.</p>}
          </article>
          <article className="rounded-2xl border border-[#12372A]/10 bg-white p-6">
            <h2 className="text-lg font-semibold">iPhone and iPad</h2>
            <ol className="mt-3 list-decimal space-y-2 pl-5 text-sm leading-6 text-[#55615C]">
              <li>Open this page in Safari.</li>
              <li>Tap the Share button.</li>
              <li>Choose “Add to Home Screen”, then tap “Add”.</li>
            </ol>
            {isIOS && <p className="mt-4 text-sm font-medium text-[#0F7A55]">You're on an Apple device. Use Safari's Share menu.</p>}
          </article>
        </section>

        <p className="mt-7 text-sm leading-6 text-[#55615C]">
          Avenize installs from the secure website. Your account still uses the normal secure sign-in process, and business data is not saved for offline use by this installation guide.
        </p>
      </div>
    </main>
  )
}
