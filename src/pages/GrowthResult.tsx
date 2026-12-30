import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { ArrowLeft, CheckCircle2, LockKeyhole } from 'lucide-react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { getPendingGrowthResult, type GrowthToolResult } from '../lib/growthToolAccess'

export default function GrowthResult() {
  const navigate = useNavigate()
  const [result, setResult] = useState<GrowthToolResult | null>(null)

  useEffect(() => {
    const pending = getPendingGrowthResult()
    if (!pending) {
      navigate('/growth', { replace: true })
      return
    }
    setResult(pending)
  }, [navigate])

  return (
    <div className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]">
      <header className="border-b border-[var(--av-border)] bg-white/85">
        <div className="max-w-3xl mx-auto px-4 sm:px-6 py-5 flex items-center justify-between">
          <Link to="/" className="inline-flex items-center gap-2 font-semibold text-lg"><AvenizeMark size={28} /><span>Avenize</span></Link>
          <span className="inline-flex items-center gap-2 text-xs text-[var(--av-text-secondary)]"><LockKeyhole size={14} /> Your private result</span>
        </div>
      </header>
      <main className="max-w-3xl mx-auto px-4 sm:px-6 py-14">
        {result && (
          <section className="av-card p-6 sm:p-10">
            <div className="flex items-center gap-2 text-sm font-semibold text-[var(--av-success)]"><CheckCircle2 size={17} /> You're signed in — your result is ready</div>
            <p className="mt-6 text-sm font-semibold uppercase tracking-[.12em] text-[var(--av-primary)]">{result.toolTitle}</p>
            <h1 className="mt-2 text-3xl sm:text-4xl font-semibold tracking-tight">Your result</h1>
            <div className="mt-7 rounded-2xl bg-[var(--av-primary-soft)] p-6">
              <p className="text-xs uppercase tracking-[.12em] text-[var(--av-text-secondary)]">{result.label}</p>
              <p className="text-4xl font-semibold mt-3 break-words">{result.value}</p>
              <p className="text-sm mt-3 leading-6 text-[var(--av-text-secondary)]">{result.note}</p>
            </div>
            <p className="mt-5 text-sm leading-6 text-[var(--av-text-secondary)]">This is an estimate based on the information you entered, not a substitute for professional financial or business advice. The result is currently carried over from this browser and is not yet saved as a workspace record.</p>
            <div className="mt-8 flex flex-col sm:flex-row gap-3">
              <Link to="/growth" className="inline-flex min-h-11 items-center justify-center gap-2 rounded-xl px-5 bg-[var(--av-primary)] text-white font-semibold"><ArrowLeft size={16} /> Explore more free tools</Link>
              <Link to="/app" className="inline-flex min-h-11 items-center justify-center rounded-xl border border-[var(--av-border)] px-5 font-semibold">Go to my workspace</Link>
            </div>
          </section>
        )}
      </main>
      <MarketingFooter />
    </div>
  )
}
