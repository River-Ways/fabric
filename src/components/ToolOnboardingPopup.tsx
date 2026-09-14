import { useEffect, useState } from 'react'
import { X, ChevronRight, Lightbulb } from 'lucide-react'
import { useToolOnboarding, TOOL_ONBOARDING_CONTENT } from '../lib/useToolOnboarding'
import { AvenizeOverlay } from './ui'

/**
 * A dismissible first-visit coachmark that explains what a tool does
 * and suggests a first action. Shows once per tool, per browser.
 */
export default function ToolOnboardingPopup({ toolKey }: { toolKey: string }) {
  const { shouldShow, markSeen } = useToolOnboarding(toolKey)
  const [visible, setVisible] = useState(false)

  useEffect(() => {
    if (shouldShow) {
      const t = setTimeout(() => setVisible(true), 400)
      return () => clearTimeout(t)
    }
  }, [shouldShow])

  const content = TOOL_ONBOARDING_CONTENT[toolKey]
  if (!visible || !content) return null

  const dismiss = () => {
    setVisible(false)
    setTimeout(markSeen, 200)
  }

  return (
    <AvenizeOverlay
      open={visible}
      onOpenChange={open => { if (!open) dismiss() }}
      kind="panel"
      side="bottom"
      closeOnScrim={false}
      ariaLabel={`Onboarding: ${content.title}`}
      className="!inset-auto !bottom-6 !right-6 !left-auto !w-[min(384px,calc(100vw-32px))] !max-h-none !rounded-[var(--av-radius-lg)] md:!bottom-6"
    >
      <div className="p-5">
        <div className="flex items-start gap-3">
          <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full" style={{ background: 'var(--av-primary-soft)' }}>
            <Lightbulb size={18} style={{ color: 'var(--av-primary)' }} />
          </div>
          <div className="min-w-0 flex-1">
            <h3 className="text-sm font-semibold" style={{ color: 'var(--av-text)' }}>{content.title}</h3>
            <p className="mt-1 text-sm leading-relaxed" style={{ color: 'var(--av-text-secondary)' }}>{content.body}</p>
          </div>
          <button type="button" onClick={dismiss} className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] transition-colors hover:bg-[var(--av-primary-soft)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ color: 'var(--av-text-muted)' }} aria-label="Dismiss">
            <X size={16} />
          </button>
        </div>
        <div className="mt-4 flex items-center justify-between gap-3">
          <span className="text-xs" style={{ color: 'var(--av-text-muted)' }}>Shows once per tool</span>
          {content.cta && (
            <button type="button" onClick={dismiss} className="flex min-h-[40px] items-center gap-1 rounded-[var(--av-radius-sm)] px-3 py-1.5 text-xs font-medium transition-colors hover:bg-[var(--av-primary-hover)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ background: 'var(--av-primary)', color: 'var(--av-surface)' }}>
              {content.cta}<ChevronRight size={14} />
            </button>
          )}
        </div>
      </div>
    </AvenizeOverlay>
  )
}
