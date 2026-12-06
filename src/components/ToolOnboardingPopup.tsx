import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { X, ChevronRight, Lightbulb } from 'lucide-react'
import { getToolOnboardingDestination, useToolOnboarding, TOOL_ONBOARDING_CONTENT } from '../lib/useToolOnboarding'

/**
 * A dismissible first-visit coachmark that explains what a tool does
 * and suggests a first action. Shows once per tool, for your account, per authenticated account.
 */
export default function ToolOnboardingPopup({ toolKey, userId }: { toolKey: string; userId: string | null }) {
  const navigate = useNavigate()
  const { shouldShow, markSeen } = useToolOnboarding(toolKey, userId)
  const [visible, setVisible] = useState(false)

  useEffect(() => {
    if (!shouldShow) {
      setVisible(false)
      return
    }
    const t = setTimeout(() => setVisible(true), 400)
    return () => clearTimeout(t)
  }, [shouldShow, toolKey, userId])

  if (!visible) return null

  const content = TOOL_ONBOARDING_CONTENT[toolKey]
  if (!content) return null

  const dismiss = () => {
    setVisible(false)
    markSeen()
  }

  const goToSuggestedAction = () => {
    const destination = getToolOnboardingDestination(toolKey)
    dismiss()
    if (destination) navigate(destination)
  }

  return (
    <div
      role="status"
      aria-label={`Onboarding: ${content.title}`}
      className="fixed bottom-[calc(5rem+env(safe-area-inset-bottom))] left-3 right-3 z-50 animate-in slide-in-from-bottom-4 duration-300 sm:bottom-6 sm:left-auto sm:right-6 sm:max-w-sm"
    >
      <div
        className="av-tool-onboarding rounded-2xl p-5"
        style={{
          background: 'var(--av-design-surface)',
          boxShadow: 'var(--av-design-shadow-hover)',
          border: '1px solid var(--av-design-line)',
        }}
      >
        <div className="flex items-start gap-3">
          <div
            className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full"
            style={{ background: 'var(--av-primary-soft)' }}
          >
            <Lightbulb size={18} style={{ color: 'var(--av-primary)' }} />
          </div>
          <div className="flex-1 min-w-0">
            <h3
              className="text-sm font-semibold"
              style={{ color: 'var(--av-text)' }}
            >
              {content.title}
            </h3>
            <p
              className="mt-1 text-sm leading-relaxed"
              style={{ color: 'var(--av-text-secondary)' }}
            >
              {content.body}
            </p>
          </div>
          <button
            type="button"
            onClick={dismiss}
            className="shrink-0 rounded-full p-1 transition hover:bg-black/5"
            style={{ color: 'var(--av-text-muted)' }}
            aria-label="Dismiss"
          >
            <X size={16} />
          </button>
        </div>

        <div className="mt-4 flex items-center justify-between">
          <span className="text-xs" style={{ color: 'var(--av-text-muted)' }}>
            Shows once per tool
          </span>
          {content.cta && (
            <button
              type="button"
              onClick={goToSuggestedAction}
              className="flex items-center gap-1 rounded-full px-3 py-1.5 text-xs font-medium transition hover:opacity-90"
              style={{
                background: 'var(--av-primary)',
                color: 'var(--av-surface)',
              }}
            >
              {content.cta}
              <ChevronRight size={14} />
            </button>
          )}
        </div>
      </div>
    </div>
  )
}
