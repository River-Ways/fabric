import { useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  ArrowRight,
  Check,
  Clock,
  Code2,
  Compass,
  Globe,
  GraduationCap,
  LayoutGrid,
  Megaphone,
  Search,
  ShoppingBag,
  Sparkles,
  Store,
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useActiveBusinessId } from '../lib/BusinessContext'
import { useExperienceContext } from '../lib/useExperienceContext'
import type { ToolKey } from '../lib/useToolAccess'
import { useAccessibleModules } from '../lib/useModuleAccess'
import { useFeatureInterest } from '../lib/featureInterest'
import {
  ACCESS_COPY,
  ECOSYSTEM_GUARDRAILS,
  canRegisterInterest,
  FEATURE_STATUS_META,
  LAYERS,
  resolveFeatureAccess,
  searchFeatures,
  sectionsForLayer,
  type CataloguedFeature,
  type FeatureAccessState,
  type FeatureLayer,
  type FeatureStatus,
} from '../lib/featureCatalogue'

const SECTION_ICON: Record<string, typeof Compass> = {
  business_os: LayoutGrid,
  intelligence: Sparkles,
  coming: Clock,
  marketplace: Store,
  commerce: ShoppingBag,
  growth: Megaphone,
  learning: GraduationCap,
  global: Globe,
  infrastructure: Code2,
}

const LAYER_ICON: Record<FeatureLayer, typeof Compass> = {
  available: LayoutGrid,
  coming: Clock,
  ecosystem: Globe,
}

function statusChip(status: FeatureStatus) {
  const base =
    'inline-flex items-center rounded-[var(--av-radius-pill)] px-2 py-0.5 text-[11px] font-medium whitespace-nowrap'
  switch (status) {
    case 'available':
      return `${base} bg-[var(--av-success-soft)] text-[var(--av-success)]`
    case 'in_development':
      return `${base} bg-[var(--av-info-soft)] text-[var(--av-info)]`
    case 'planned':
      return `${base} bg-[var(--av-primary-soft)] text-[var(--av-primary)]`
    case 'under_consideration':
      return `${base} bg-[var(--av-surface-3)] text-[var(--av-text-secondary)]`
    case 'post_ads':
      return `${base} bg-[var(--av-warning-soft)] text-[var(--av-warning)]`
    default:
      return base
  }
}

function FeatureCard({
  feature,
  access,
  isPrivileged,
  interested,
  interestAvailable,
  pending,
  onInterest,
}: {
  feature: CataloguedFeature
  access: FeatureAccessState
  isPrivileged: boolean
  interested: boolean
  interestAvailable: boolean | null
  pending: boolean
  onInterest: (featureKey: string) => void
}) {
  const copy = ACCESS_COPY[access]
  const registrable = canRegisterInterest(feature)
  const hint =
    access === 'coming' && !registrable
      ? FEATURE_STATUS_META[feature.status].description
      : copy.hint

  return (
    <article
      className="flex flex-col gap-3 rounded-[var(--av-radius-lg)] bg-[var(--av-surface)] p-5 shadow-[var(--av-shadow-sm)]"
      data-feature-key={feature.key}
      data-feature-access={access}
    >
      <div className="flex items-start justify-between gap-3">
        <h3 className="text-sm font-semibold leading-5 text-[var(--av-text)]">{feature.name}</h3>
        {feature.status !== 'available' && (
          <span className={statusChip(feature.status)}>{FEATURE_STATUS_META[feature.status].label}</span>
        )}
      </div>

      <p className="text-sm leading-6 text-[var(--av-text-secondary)]">{feature.summary}</p>

      {feature.note && (
        <p className="rounded-[var(--av-radius-sm)] bg-[var(--av-surface-2)] px-3 py-2 text-xs leading-5 text-[var(--av-text-muted)]">
          {feature.note}
        </p>
      )}

      <div className="mt-auto flex flex-wrap items-center gap-x-3 gap-y-2 pt-1">
        {access === 'open' && feature.route ? (
          <Link
            to={feature.route}
            aria-label={`Open ${feature.name}`}
            className="inline-flex items-center gap-1.5 rounded-[var(--av-radius-sm)] text-sm font-medium text-[var(--av-primary)] hover:underline"
          >
            Open <ArrowRight size={14} strokeWidth={2} />
          </Link>
        ) : access === 'requires_access' ? (
          <>
            <span className="text-sm font-medium text-[var(--av-text-muted)]">{copy.label}</span>
            {isPrivileged && (
              <Link to="/upgrade" className="text-sm font-medium text-[var(--av-primary)] hover:underline">
                View plans
              </Link>
            )}
          </>
        ) : access === 'not_enabled' ? (
          <span className="text-sm font-medium text-[var(--av-text-muted)]">{copy.label}</span>
        ) : !registrable ? (
          <span className="text-sm font-medium text-[var(--av-text-muted)]">{copy.label}</span>
        ) : interestAvailable === false ? (
          <span className="text-sm font-medium text-[var(--av-text-muted)]">
            Interest registration unavailable
          </span>
        ) : (
          <button
            type="button"
            onClick={() => onInterest(feature.key)}
            disabled={pending || interested || interestAvailable === null}
            aria-pressed={interested}
            className="inline-flex items-center gap-1.5 rounded-[var(--av-radius-sm)] border border-[var(--av-border)] px-3 py-1.5 text-xs font-medium text-[var(--av-text)] transition hover:border-[var(--av-border-strong)] disabled:cursor-not-allowed disabled:opacity-60"
          >
            {interested ? (
              <>
                <Check size={13} strokeWidth={2.5} /> Interest recorded
              </>
            ) : pending ? (
              'Recording…'
            ) : (
              "I'm interested"
            )}
          </button>
        )}
      </div>

      <p className="text-xs leading-5 text-[var(--av-text-muted)]">{hint}</p>
    </article>
  )
}

export default function FeaturesDirectory() {
  const { staff } = useAuth()
  const { isPrivileged, isToolAuthorized } = useExperienceContext()
  const { modules, loading: modulesLoading, resolved: modulesResolved } = useAccessibleModules()
  const businessId = useActiveBusinessId(staff)
  const { registered, available: interestAvailable, pending, error, register } = useFeatureInterest(businessId)
  const [layer, setLayer] = useState<FeatureLayer>('available')
  const [query, setQuery] = useState('')

  // An empty set is only meaningful once the server has answered. `resolved`
  // separates "nothing is accessible" from "the answer is unavailable".
  const moduleStateKnown = !modulesLoading && modulesResolved

  const context = useMemo(
    () => ({
      isToolAuthorized: (toolKey: string) => isToolAuthorized(toolKey as ToolKey),
      isModuleAccessible: (moduleKey: string) => modules.has(moduleKey),
      moduleStateKnown,
      isPrivileged,
    }),
    [isToolAuthorized, modules, moduleStateKnown, isPrivileged],
  )

  const matches = useMemo(() => searchFeatures(query, layer), [query, layer])
  const sections = useMemo(
    () =>
      sectionsForLayer(layer)
        .map((section) => ({
          ...section,
          features: matches.filter((match) => match.section.id === section.id).map((match) => match.feature),
        }))
        .filter((section) => section.features.length > 0),
    [layer, matches],
  )

  const layerMeta = LAYERS.find((entry) => entry.id === layer)!
  const totalForLayer = useMemo(
    () => searchFeatures('', layer).length,
    [layer],
  )

  return (
    <div className="mx-auto max-w-6xl px-4 py-8 sm:px-6 lg:px-8">
      <header className="max-w-3xl">
        <p className="text-xs font-semibold uppercase tracking-[0.14em] text-[var(--av-primary)]">
          Explore Avenize
        </p>
        <h1 className="mt-2 text-2xl font-semibold tracking-tight text-[var(--av-text)] sm:text-3xl">
          Everything your business needs. One place.
        </h1>
        <p className="mt-3 text-sm leading-6 text-[var(--av-text-secondary)]">
          Explore the tools you can use today, what is being built, and where Avenize is heading.
          Discoverability is not access: opening a feature is still decided by your plan, your role
          and whether the module is enabled for your workspace.
        </p>
      </header>

      <div className="mt-6 flex flex-col gap-4">
        <label className="relative block max-w-xl">
          <span className="sr-only">Search features, tools and capabilities</span>
          <Search
            size={16}
            strokeWidth={2}
            aria-hidden="true"
            className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]"
          />
          <input
            type="search"
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder="Search features, tools and capabilities…"
            aria-label="Search features, tools and capabilities"
            className="w-full rounded-[var(--av-radius-md)] border border-[var(--av-border)] bg-[var(--av-surface)] py-2.5 pl-9 pr-3 text-sm text-[var(--av-text)] placeholder:text-[var(--av-text-muted)] focus:border-[var(--av-primary)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary-soft)]"
          />
        </label>

        <div
          role="tablist"
          aria-label="Feature layers"
          className="flex flex-wrap gap-2 rounded-[var(--av-radius-lg)] bg-[var(--av-surface-2)] p-1"
        >
          {LAYERS.map((entry) => {
            const Icon = LAYER_ICON[entry.id]
            const selected = entry.id === layer
            return (
              <button
                key={entry.id}
                type="button"
                role="tab"
                aria-selected={selected}
                onClick={() => setLayer(entry.id)}
                className={`inline-flex items-center gap-2 rounded-[var(--av-radius-md)] px-3 py-2 text-sm font-medium transition ${
                  selected
                    ? 'bg-[var(--av-surface)] text-[var(--av-text)] shadow-[var(--av-shadow-sm)]'
                    : 'text-[var(--av-text-muted)] hover:text-[var(--av-text)]'
                }`}
              >
                <Icon size={15} strokeWidth={2} aria-hidden="true" />
                {entry.label}
                <span className="rounded-[var(--av-radius-pill)] bg-[var(--av-surface-3)] px-1.5 py-0.5 text-[11px] text-[var(--av-text-secondary)]">
                  {entry.id === layer ? totalForLayer : searchFeatures('', entry.id).length}
                </span>
              </button>
            )
          })}
        </div>

        <p className="text-sm leading-6 text-[var(--av-text-muted)]">{layerMeta.description}</p>

        {layer === 'ecosystem' && (
          <section
            aria-label="Ecosystem boundaries"
            className="rounded-[var(--av-radius-lg)] border border-[var(--av-border)] bg-[var(--av-warning-soft)] p-4"
          >
            <h2 className="text-sm font-semibold text-[var(--av-text)]">Before you explore the ecosystem</h2>
            <ul className="mt-2 space-y-1.5">
              {ECOSYSTEM_GUARDRAILS.map((line) => (
                <li key={line} className="flex gap-2 text-xs leading-5 text-[var(--av-text-secondary)]">
                  <span aria-hidden="true" className="mt-[7px] h-1 w-1 shrink-0 rounded-full bg-[var(--av-warning)]" />
                  {line}
                </li>
              ))}
            </ul>
          </section>
        )}

        {error && (
          <p role="alert" className="rounded-[var(--av-radius-md)] bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">
            {error}
          </p>
        )}
      </div>

      {sections.length === 0 ? (
        <div className="mt-8 rounded-[var(--av-radius-lg)] bg-[var(--av-surface)] p-8 text-center shadow-[var(--av-shadow-sm)]">
          <p className="text-sm font-medium text-[var(--av-text)]">
            {query ? `No features match “${query}”.` : 'Nothing to show in this layer yet.'}
          </p>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">
            {query
              ? 'Try a different word, or browse the Available layer.'
              : 'Check another layer, or search across everything.'}
          </p>
        </div>
      ) : (
        <div className="mt-8 space-y-10">
          {sections.map((section) => {
            const Icon = SECTION_ICON[section.id] ?? Compass
            return (
              <section key={section.id} aria-labelledby={`section-${section.id}`}>
                <div className="flex items-start gap-3">
                  <span className="mt-0.5 flex h-9 w-9 shrink-0 items-center justify-center rounded-[var(--av-radius-md)] bg-[var(--av-primary-soft)] text-[var(--av-primary)]">
                    <Icon size={18} strokeWidth={2} aria-hidden="true" />
                  </span>
                  <div className="min-w-0">
                    <h2 id={`section-${section.id}`} className="text-base font-semibold text-[var(--av-text)]">
                      {section.title}
                    </h2>
                    <p className="mt-1 max-w-3xl text-sm leading-6 text-[var(--av-text-muted)]">
                      {section.intro}
                    </p>
                  </div>
                </div>

                <div className="mt-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
                  {section.features.map((feature) => {
                    const access = resolveFeatureAccess(feature, context)
                    return (
                      <FeatureCard
                        key={feature.key}
                        feature={feature}
                        access={access}
                        isPrivileged={isPrivileged}
                        interested={registered.has(feature.key)}
                        interestAvailable={interestAvailable}
                        pending={pending === feature.key}
                        onInterest={register}
                      />
                    )
                  })}
                </div>
              </section>
            )
          })}
        </div>
      )}

      <p className="mt-10 text-xs leading-5 text-[var(--av-text-muted)]">
        Feature statuses come from the Avenize product catalogue, not from page copy. Nothing in the
        Coming or Ecosystem layers is usable today, and no release date is implied.
      </p>
    </div>
  )
}
