import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { X, ChevronRight, Lightbulb } from 'lucide-react'
import { useToolOnboarding, TOOL_ONBOARDING_CONTENT } from '../lib/useToolOnboarding'

// These are the canonical app routes for the first useful action in each tool.
// Navigation respects the existing route guards, module entitlements and roles.
const TOOL_DESTINATIONS: Record<string, string> = {
  dashboard: '/app',
  chat: '/app/chat',
  tasks: '/app/tasks?action=create',
  calendar: '/app/calendar',
  crm: '/app/crm?action=create-contact',
  projects: '/app/projects',
  finance: '/app/invoices?action=create-invoice',
  people: '/app/people?action=invite',
  meetings: '/app/meetings',
}

/**
 * A dismissible first-visit coachmark that explains what a tool does
 * and suggests a first action. Shows once per tool, per browser.
 */
export default function ToolOnboardingPopup({ toolKey }: { toolKey: string }) {
  const navigate = useNavigate()
  const { shouldShow, markSeen } = useToolOnboarding(toolKey)
  const [visible, setVisible] = useState(false)

  useEffect(() => {
    if (shouldShow) {
      const t = setTimeout(() => setVisible(true), 400)
      return () => clearTimeout(t)
    }
  }, [shouldShow])

  if (!visible) return null

  const content = TOOL_ONBOARDING_CONTENT[toolKey]
  if (!content) return null

  const dismiss = () => {
    setVisible(false)
    markSeen()
  }

  const takeAction = () => {
    const destination = TOOL_DESTINATIONS[toolKey]
    dismiss()
    if (destination) navigate(destination)
  }

  return (
    <div
      role="dialog"
      aria-label={`Onboarding: ${content.title}`}
      className="fixed bottom-6 right-6 z-50 max-w-sm animate-in slide-in-from-bottom-4 duration-300"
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
              onClick={takeAction}
              className="flex items-center gap-1 rounded-full px-3 py-1.5 text-xs font-medium transition hover:opacity-90"
              aria-label={`${content.cta} and open ${content.title}`}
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
