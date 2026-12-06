import { useState } from 'react'
import { MessageCircle, X } from 'lucide-react'
import { getAvenSignal, type AvenEvent } from '../lib/aven/signals'

export type AvenMood = 'calm' | 'curious' | 'encouraging' | 'concerned' | 'confident' | 'celebrating'

type Props = {
  message?: string
  mood?: AvenMood
  event?: AvenEvent
  onOpenAssistant?: () => void
}

const moodCopy: Record<AvenMood, string> = {
  calm: 'I’m here when you need a hand.',
  curious: 'Let’s take a closer look.',
  encouraging: 'You’re making progress. Keep going.',
  concerned: 'Something may need your attention.',
  confident: 'Ready when you are.',
  celebrating: 'That’s a meaningful step forward.',
}

export default function AvenCompanion({ message, mood, event = 'none', onOpenAssistant }: Props) {
  const [open, setOpen] = useState(false)
  const [hidden, setHidden] = useState(false)
  const signal = getAvenSignal(event)
  const activeMood = mood ?? signal.mood
  if (hidden) return null

  return (
    <aside aria-label="AVEN companion" className="fixed bottom-24 right-4 z-40 flex flex-col items-end gap-2">
      {open && (
        <div role="status" aria-live="polite" className="w-[min(19rem,calc(100vw-2rem))] rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 shadow-xl">
          <div className="mb-2 flex items-center justify-between">
            <div className="flex items-center gap-2">
              <span aria-hidden="true" className="grid h-8 w-8 place-items-center rounded-xl bg-[var(--av-bg)] text-sm font-bold text-[var(--av-accent)]">A</span>
              <span className="font-semibold text-[var(--av-text)]">AVEN</span>
            </div>
            <button type="button" aria-label="Close AVEN message" onClick={() => setOpen(false)} className="rounded-lg p-1 text-[var(--av-text-muted)] hover:bg-[var(--av-bg)]"><X size={16} /></button>
          </div>
          <p className="text-sm text-[var(--av-text)]">{message || (event === 'none' ? moodCopy[activeMood] : signal.message)}</p>
          {onOpenAssistant && <button type="button" onClick={onOpenAssistant} className="mt-3 rounded-xl bg-[var(--av-primary)] px-3 py-2 text-sm font-medium text-white">Ask Avenize</button>}
          <button type="button" onClick={() => setHidden(true)} className="ml-3 mt-3 text-xs text-[var(--av-text-muted)] underline">Hide companion</button>
        </div>
      )}
      <button type="button" aria-label={open ? 'Close AVEN companion' : 'Open AVEN companion'} aria-expanded={open}
        onClick={() => setOpen(value => !value)}
        className="grid h-12 w-12 place-items-center rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] text-[var(--av-accent)] shadow-lg transition-transform hover:-translate-y-0.5 motion-reduce:transition-none focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-accent)]">
        <MessageCircle size={21} />
      </button>
    </aside>
  )
}
