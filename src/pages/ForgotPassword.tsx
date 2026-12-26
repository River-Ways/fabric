import { useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useSupabaseCaptcha } from '../components/auth/SupabaseCaptcha'

export default function ForgotPassword() {
  const [email, setEmail] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [success, setSuccess] = useState(false)
  const captcha = useSupabaseCaptcha()

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!captcha.ready) {
      setError('Complete the security check before requesting a reset link.')
      return
    }
    setLoading(true)
    setError(null)

    try {
      const { error } = await supabase.auth.resetPasswordForEmail(email, {
        redirectTo: `${window.location.origin}/auth/callback?type=recovery`,
        captchaToken: captcha.captchaToken,
      })

      if (error) setError(error.message)
      else setSuccess(true)
    } catch (err) {
      setError((err as Error)?.message || 'Could not request a reset link. Please try again.')
    } finally {
      captcha.reset()
      setLoading(false)
    }
  }

  if (success) {
    return (
      <div data-avenize-perspective="see-understand-decide-act-learn-improve" className="av-auth-page min-h-screen flex items-center justify-center bg-[var(--av-home-bg)]">
        <div className="w-full max-w-sm bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-8 text-center space-y-5">
          <div className="w-16 h-16 rounded-full bg-[var(--av-success-soft)] flex items-center justify-center mx-auto">
            <svg className="w-8 h-8 text-[var(--av-success)]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M3 8l7.89 5.26a2 2 0 002.22 0L21 8M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z" />
            </svg>
          </div>
          <h2 className="text-xl font-semibold">Check your email</h2>
          <p className="text-sm text-[var(--av-text-secondary)]">
            We sent a password reset link to <span className="font-medium">{email}</span>
          </p>
          <p className="text-xs text-[var(--av-text)]">
            Didn't receive it? Check your spam folder or{' '}
            <button onClick={() => setSuccess(false)} className="text-[var(--av-primary)] hover:underline">
              try again
            </button>
          </p>
          <Link 
            to="/login" 
            className="block text-sm text-[var(--av-primary)] hover:underline font-medium"
          >
            ← Back to sign in
          </Link>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-[var(--av-home-bg)]">
      <div className="w-full max-w-sm bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-8 space-y-5">
        <div className="text-center">
          <div className="mb-4"><span className="block text-2xl font-bold tracking-tight text-[var(--av-primary)]">avenize</span><span className="mt-1 block text-[9px] font-semibold uppercase tracking-[0.14em] text-[var(--av-text-secondary)]">Business Operating System</span></div>
          <h2 className="text-xl font-semibold">Reset password</h2>
          <p className="text-sm text-[var(--av-text)] mt-1">
            Enter your email and we'll send you a reset link
          </p>
        </div>

        {error && (
          <div className="bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-lg px-4 py-3 text-sm">
            {error}
          </div>
        )}

        <form onSubmit={handleSubmit} className="space-y-4">
          <input
            type="email"
            required
            placeholder="Enter your email"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            className="w-full rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30"
          />

          {captcha.widget}
          <button
            type="submit"
            disabled={loading || !captcha.ready}
            className="w-full rounded-lg avenize-gradient text-[var(--av-surface)] py-3 text-sm font-medium hover:opacity-90 transition disabled:opacity-50"
          >
            {loading ? 'Sending...' : 'Send reset link'}
          </button>
        </form>

        <p className="text-center">
          <Link to="/login" className="text-sm text-[var(--av-primary)] hover:underline">
            ← Back to sign in
          </Link>
        </p>
      </div>
    </div>
  )
}
