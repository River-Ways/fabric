import { useState } from 'react'
import { Palette, Check } from 'lucide-react'
import { useAppearance, type AccentChoice, type DensityChoice } from '../../lib/appearance'

interface Props {
  userId?: string | null
}

const ACCENTS: Array<{ key: AccentChoice; label: string; swatch: string }> = [
  { key: 'obsidian', label: 'Obsidian', swatch: 'var(--av-primary)' },
  { key: 'lime', label: 'Electric Lime', swatch: 'var(--av-accent-lime)' },
]

const DENSITIES: Array<{ key: DensityChoice; label: string }> = [
  { key: 'comfortable', label: 'Comfortable' },
  { key: 'compact', label: 'Compact' },
]

export default function SupportAppearanceMenu({ userId }: Props) {
  const [open, setOpen] = useState(false)
  const { appearance, setAccent, setDensity, reset } = useAppearance(userId)

  return (
    <div className="relative">
      <button
        type="button"
        onClick={() => setOpen((value) => !value)}
        aria-expanded={open}
        aria-haspopup="dialog"
        className="inline-flex items-center gap-2 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
      >
        <Palette size={16} aria-hidden="true" />
        Appearance
      </button>

      {open && (
        <div
          role="dialog"
          aria-label="Your appearance"
          className="absolute right-0 z-30 mt-2 w-72 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 shadow-[var(--av-shadow-lg)]"
        >
          <p className="text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">Accent</p>
          <div className="mt-2 grid grid-cols-2 gap-2">
            {ACCENTS.map((accent) => {
              const active = appearance.accent === accent.key
              return (
                <button
                  key={accent.key}
                  type="button"
                  onClick={() => setAccent(accent.key)}
                  aria-pressed={active}
                  className={`flex items-center gap-2 rounded-xl border px-3 py-2 text-left text-sm ${
                    active
                      ? 'border-[var(--av-primary)] bg-[var(--av-primary-soft)] text-[var(--av-text)]'
                      : 'border-[var(--av-border)] text-[var(--av-text-secondary)]'
                  }`}
                >
                  <span
                    aria-hidden="true"
                    className="h-4 w-4 rounded-full border border-[var(--av-border)]"
                    style={{ backgroundColor: accent.swatch }}
                  />
                  <span className="flex-1">{accent.label}</span>
                  {active && <Check size={14} aria-hidden="true" />}
                </button>
              )
            })}
          </div>

          <p className="mt-4 text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">Density</p>
          <div className="mt-2 grid grid-cols-2 gap-2">
            {DENSITIES.map((density) => {
              const active = appearance.density === density.key
              return (
                <button
                  key={density.key}
                  type="button"
                  onClick={() => setDensity(density.key)}
                  aria-pressed={active}
                  className={`rounded-xl border px-3 py-2 text-sm ${
                    active
                      ? 'border-[var(--av-primary)] bg-[var(--av-primary-soft)] text-[var(--av-text)]'
                      : 'border-[var(--av-border)] text-[var(--av-text-secondary)]'
                  }`}
                >
                  {density.label}
                </button>
              )
            })}
          </div>

          <p className="mt-4 text-xs text-[var(--av-text-muted)]">
            This changes your view only. Workspace logo, name and brand colours live in Branding.
          </p>
          <button
            type="button"
            onClick={reset}
            className="mt-3 text-xs font-medium text-[var(--av-primary)]"
          >
            Reset to default
          </button>
        </div>
      )}
    </div>
  )
}
