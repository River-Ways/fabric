/**
 * Beta Feedback Button
 * In-app bug reporting with automatic context capture.
 */
import { useState, useCallback } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { Bug, X, Send, CheckCircle2, ChevronDown, ChevronUp, AlertTriangle, Loader2 } from 'lucide-react'
import { getCapturedErrors, clearCapturedErrors, formatErrorsForDisplay } from '../lib/errorCapture'
import { AvenizeOverlay } from './ui'

interface BetaFeedbackButtonProps { className?: string }

export default function BetaFeedbackButton({ className = '' }: BetaFeedbackButtonProps) {
  const { staff } = useAuth()
  const [isOpen, setIsOpen] = useState(false)
  const [description, setDescription] = useState('')
  const [showErrors, setShowErrors] = useState(false)
  const [submitting, setSubmitting] = useState(false)
  const [submitted, setSubmitted] = useState(false)
  const [submitError, setSubmitError] = useState<string | null>(null)
  const capturedErrors = getCapturedErrors()

  const submitFeedback = useCallback(async () => {
    if (!description.trim()) { setSubmitError('Please describe what happened'); return }
    setSubmitting(true)
    setSubmitError(null)
    try {
      const { error } = await supabase.from('beta_feedback').insert({
        business_id: staff?.business_id,
        staff_id: staff?.id,
        route: window.location.pathname,
        description: description.trim(),
        user_agent: navigator.userAgent,
        console_errors: JSON.stringify(capturedErrors.slice(-10)),
        app_version: import.meta.env.VITE_GIT_SHA || 'unknown',
      })
      if (error) throw error
      clearCapturedErrors()
      setSubmitted(true)
      setDescription('')
      setTimeout(() => { setSubmitted(false); setIsOpen(false) }, 3000)
    } catch (err) {
      console.error('Failed to submit feedback:', err)
      setSubmitError('Failed to submit. Please try again.')
    } finally { setSubmitting(false) }
  }, [description, staff, capturedErrors])

  if (!staff?.is_beta_tester) return null

  return (
    <>
      <button
        type="button"
        onClick={() => setIsOpen(true)}
        className={`fixed bottom-24 right-6 z-[var(--av-layer-taskbar)] inline-flex min-h-[44px] items-center gap-2 rounded-full border px-4 py-3 text-white shadow-[var(--av-elevation-float)] transition-transform hover:scale-[1.02] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] ${className}`}
        style={{ background: 'var(--av-primary)', borderColor: 'var(--av-primary)' }}
        title="Report a bug"
        aria-label="Report a bug"
      >
        <Bug size={18} />
        <span className="text-sm font-medium">Feedback</span>
        {capturedErrors.length > 0 && (
          <span className="absolute -right-1 -top-1 flex h-5 min-w-5 items-center justify-center rounded-full px-1 text-xs font-medium" style={{ background: 'var(--av-danger)', color: 'var(--av-surface)' }}>
            {capturedErrors.length}
          </span>
        )}
      </button>

      <AvenizeOverlay
        open={isOpen}
        onOpenChange={open => { if (!open) setIsOpen(false) }}
        kind="modal"
        side="center"
        ariaLabel="Report a Bug"
      >
        <div className="w-full max-w-md overflow-hidden">
          <div className="flex items-center justify-between gap-3 border-b p-4" style={{ borderColor: 'var(--av-border)' }}>
            <div className="flex items-center gap-3">
              <div className="flex h-10 w-10 items-center justify-center rounded-[var(--av-radius-md)]" style={{ background: 'var(--av-warning-soft)' }}><Bug size={20} style={{ color: 'var(--av-warning)' }} /></div>
              <div><h2 className="font-semibold" style={{ color: 'var(--av-text)' }}>Report a Bug</h2><p className="text-xs" style={{ color: 'var(--av-text-muted)' }}>Current page: {window.location.pathname}</p></div>
            </div>
            <button type="button" onClick={() => setIsOpen(false)} className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-[var(--av-radius-sm)] hover:bg-[var(--av-primary-soft)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" aria-label="Close"><X size={20} style={{ color: 'var(--av-text-muted)' }} /></button>
          </div>

          <div className="space-y-4 p-4">
            {submitted ? (
              <div className="py-8 text-center">
                <div className="mx-auto mb-4 flex h-16 w-16 items-center justify-center rounded-full" style={{ background: 'var(--av-success-soft)' }}><CheckCircle2 size={32} style={{ color: 'var(--av-success)' }} /></div>
                <h3 className="text-lg font-semibold" style={{ color: 'var(--av-text)' }}>Thanks for your feedback!</h3>
                <p className="mt-1 text-sm" style={{ color: 'var(--av-text-secondary)' }}>We'll look into this issue right away.</p>
              </div>
            ) : (
              <>
                <div>
                  <label className="mb-2 block text-sm font-medium" style={{ color: 'var(--av-text)' }}>What happened?</label>
                  <textarea value={description} onChange={e => setDescription(e.target.value)} placeholder="Describe the issue you're experiencing..." className="w-full resize-none rounded-[var(--av-radius-md)] px-4 py-3 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ background: 'var(--av-surface-2)', border: '1px solid var(--av-border)', color: 'var(--av-text)' }} rows={4} autoFocus />
                </div>
                {capturedErrors.length > 0 && (
                  <div className="overflow-hidden rounded-[var(--av-radius-md)]" style={{ background: 'var(--av-danger-soft)' }}>
                    <button type="button" onClick={() => setShowErrors(!showErrors)} className="flex min-h-[44px] w-full items-center justify-between p-3 hover:bg-[var(--av-primary-subtle)]">
                      <span className="flex items-center gap-2 text-sm font-medium" style={{ color: 'var(--av-danger)' }}><AlertTriangle size={16} />{capturedErrors.length} console error{capturedErrors.length !== 1 ? 's' : ''} captured</span>
                      {showErrors ? <ChevronUp size={16} style={{ color: 'var(--av-danger)' }} /> : <ChevronDown size={16} style={{ color: 'var(--av-danger)' }} />}
                    </button>
                    {showErrors && <div className="px-3 pb-3"><pre className="max-h-48 overflow-auto whitespace-pre-wrap rounded-[var(--av-radius-sm)] p-3 text-xs font-mono" style={{ color: 'var(--av-danger)', background: 'var(--av-surface)' }}>{formatErrorsForDisplay()}</pre></div>}
                  </div>
                )}
                <div className="text-xs" style={{ color: 'var(--av-text-muted)' }}>App version: {import.meta.env.VITE_GIT_SHA || 'development'}</div>
                {submitError && <div className="rounded-[var(--av-radius-sm)] px-3 py-2 text-sm" style={{ color: 'var(--av-danger)', background: 'var(--av-danger-soft)' }}>{submitError}</div>}
              </>
            )}
          </div>

          {!submitted && (
            <div className="flex justify-end gap-3 border-t p-4" style={{ borderColor: 'var(--av-border)' }}>
              <button type="button" onClick={() => setIsOpen(false)} className="min-h-[44px] rounded-[var(--av-radius-sm)] px-4 py-2 text-sm font-medium hover:bg-[var(--av-surface-2)]">Cancel</button>
              <button type="button" onClick={submitFeedback} disabled={submitting || !description.trim()} className="inline-flex min-h-[44px] items-center gap-2 rounded-[var(--av-radius-sm)] px-4 py-2 text-sm font-medium disabled:cursor-not-allowed disabled:opacity-50" style={{ background: 'var(--av-primary)', color: 'var(--av-surface)' }}>
                {submitting ? <><Loader2 size={16} className="animate-spin" />Sending...</> : <><Send size={16} />Send Feedback</>}
              </button>
            </div>
          )}
        </div>
      </AvenizeOverlay>
    </>
  )
}
