import { ArrowRight, Eye, Lightbulb, CheckCircle2, RotateCcw, Zap } from 'lucide-react'

const STEPS = [
  { label: 'See', detail: 'Recognize what changed.', icon: Eye },
  { label: 'Understand', detail: 'Know why it matters.', icon: Lightbulb },
  { label: 'Decide', detail: 'Choose the next move.', icon: CheckCircle2 },
  { label: 'Act', detail: 'Move work forward.', icon: Zap },
  { label: 'Learn', detail: 'Record what happened.', icon: RotateCcw },
  { label: 'Improve', detail: 'Make the next cycle better.', icon: ArrowRight },
]

export function PerspectiveExperienceStrip() {
  return (
    <section
      className="av-card-base av-visual-card av-perspective-strip"
      aria-labelledby="avenize-operating-loop-title"
    >
      <div className="av-perspective-strip__intro">
        <div>
          <p className="av-eyebrow !mb-1">How Avenize works</p>
          <h2 id="avenize-operating-loop-title" className="text-lg font-semibold text-[var(--av-text)]">
            From signal to better action.
          </h2>
          <p className="mt-1 max-w-2xl text-sm text-[var(--av-text-secondary)]">
            Avenize keeps the complexity in the system: it helps you see what changed, understand the context, decide what matters, act, and learn from the result.
          </p>
        </div>
      </div>
      <ol className="av-perspective-strip__steps">
        {STEPS.map(({ label, detail, icon: Icon }, index) => (
          <li key={label} className="av-perspective-strip__step">
            <span className="av-perspective-strip__index" aria-hidden="true">{index + 1}</span>
            <Icon size={16} className="text-[var(--av-primary)]" aria-hidden="true" />
            <span className="min-w-0">
              <strong>{label}</strong>
              <small>{detail}</small>
            </span>
          </li>
        ))}
      </ol>
    </section>
  )
}
