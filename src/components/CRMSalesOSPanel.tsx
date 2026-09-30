import { ArrowRight, Brain, MessageCircle, Radar, Sparkles } from 'lucide-react'

const ACTIONS = [
  {
    title: 'Recover stalled revenue',
    description: 'Find open deals that have gone quiet, check the evidence, and decide the next move.',
    question: 'Review my CRM for stalled revenue. Identify the open deals that need attention, explain the evidence for each, and tell me the next action to consider.',
    icon: Radar,
  },
  {
    title: 'Prepare follow-ups',
    description: 'Turn pipeline context into a focused follow-up list without losing customer history.',
    question: 'Prepare my CRM follow-up list. Prioritize customers and deals that need a follow-up, using live pipeline, activity, invoice and meeting context.',
    icon: MessageCircle,
  },
  {
    title: 'Understand a customer',
    description: 'Ask Sarah to assemble the customer, revenue and delivery context before you act.',
    question: 'Give me a customer relationship briefing from my CRM. Include open deals, pipeline value, recent activity, invoices, payments, projects and any evidence-backed risks.',
    icon: Brain,
  },
]

export default function CRMSalesOSPanel() {
  const askSarah = (question: string) => {
    window.location.assign(`/app/ask?q=${encodeURIComponent(question)}`)
  }

  return (
    <section className="mb-6 overflow-hidden rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface)] shadow-[var(--av-elevation-1)]">
      <div className="border-b border-[var(--av-border)] px-5 py-4">
        <div className="flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]">
          <Sparkles size={16} className="text-[var(--av-primary)]" />
          CRM operating layer
        </div>
        <p className="mt-1 max-w-2xl text-xs leading-5 text-[var(--av-text-secondary)]">
          Move from recording customer activity to understanding what needs attention and preparing the next move.
          Sarah uses Avenize's live business context and keeps execution subject to your permissions and approval rules.
        </p>
      </div>
      <div className="grid gap-3 p-5 md:grid-cols-3">
        {ACTIONS.map(({ title, description, question, icon: Icon }) => (
          <button
            key={title}
            type="button"
            onClick={() => askSarah(question)}
            className="group rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-4 text-left transition hover:-translate-y-0.5 hover:border-[var(--av-primary)]/40"
          >
            <div className="mb-3 flex h-9 w-9 items-center justify-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]">
              <Icon size={17} />
            </div>
            <div className="flex items-center justify-between gap-2">
              <h3 className="text-sm font-semibold text-[var(--av-text)]">{title}</h3>
              <ArrowRight size={15} className="text-[var(--av-text-tertiary)] transition group-hover:translate-x-0.5" />
            </div>
            <p className="mt-1 text-xs leading-5 text-[var(--av-text-secondary)]">{description}</p>
          </button>
        ))}
      </div>
    </section>
  )
}
