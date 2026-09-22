/**
 * Legal document registry.
 *
 * Every public legal document is declared here with the metadata Phase 27
 * requires: version, effective date, last-updated date, and a change history.
 * The registry is the single source of truth — the Trust centre, the footer and
 * each page all read from it, so a document cannot drift out of sync with the
 * version it claims to be.
 *
 * `requiresCounsel` marks clauses that describe jurisdiction-specific
 * obligations which have not been reviewed by a lawyer. These are surfaced to
 * the reader rather than hidden, because presenting unreviewed text as settled
 * legal advice would be misleading.
 */

export interface LegalChange {
  version: string
  date: string
  summary: string
}

export interface LegalDocument {
  /** Route path, e.g. "/legal/privacy". */
  path: string
  title: string
  /** One line describing what the document covers, shown on the Trust hub. */
  summary: string
  version: string
  effectiveDate: string
  updatedDate: string
  history: LegalChange[]
  /** True when the document contains clauses awaiting qualified legal review. */
  requiresCounsel?: boolean
  /** Grouping on the Trust hub. */
  group: 'Privacy' | 'Terms' | 'Trust' | 'Data' | 'Billing'
}

const V1 = '2026-09-21'

export const LEGAL_DOCUMENTS: readonly LegalDocument[] = [
  {
    path: '/legal/privacy',
    title: 'Privacy Policy',
    summary: 'What personal data Avenize collects, why, where it is stored and how it is removed.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Privacy',
    history: [{ version: '1.0', date: V1, summary: 'First versioned policy.' }],
    requiresCounsel: true,
  },
  {
    path: '/legal/terms',
    title: 'Terms of Service',
    summary: 'The agreement covering accounts, subscriptions, acceptable use and liability.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Terms',
    history: [{ version: '1.0', date: V1, summary: 'First versioned terms.' }],
    requiresCounsel: true,
  },
  {
    path: '/legal/cookies',
    title: 'Cookie Policy',
    summary: 'The cookies and similar technologies Avenize actually sets, and how to control them.',
    version: '2.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Privacy',
    history: [
      { version: '1.0', date: '2026-08-03', summary: 'Initial cookie list.' },
      { version: '2.0', date: V1, summary: 'Aligned with the four-category consent model and Consent Mode v2 signals.' },
    ],
  },
  {
    path: '/legal/ai-transparency',
    title: 'AI Transparency',
    summary: 'Where Avenize uses AI, what it produces, what data it receives and what stays human-reviewed.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Trust',
    history: [{ version: '1.0', date: V1, summary: 'First disclosure of AI usage across the product.' }],
    requiresCounsel: true,
  },
  {
    path: '/legal/security',
    title: 'Security',
    summary: 'The security controls Avenize implements, described without overstating them.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Trust',
    history: [{ version: '1.0', date: V1, summary: 'First security overview.' }],
  },
  {
    path: '/legal/subprocessors',
    title: 'Subprocessors',
    summary: 'The third parties that process data on Avenize\'s behalf, and what each one handles.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Data',
    history: [{ version: '1.0', date: V1, summary: 'First subprocessor list.' }],
  },
  {
    path: '/legal/data-processing',
    title: 'Data Processing Addendum',
    summary: 'Controller and processor roles, confidentiality, transfers and breach cooperation.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Data',
    history: [{ version: '1.0', date: V1, summary: 'First DPA.' }],
    requiresCounsel: true,
  },
  {
    path: '/legal/data-storage',
    title: 'Data Storage',
    summary: 'Where Avenize data lives, how it is isolated between businesses and how it is backed up.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Data',
    history: [{ version: '1.0', date: V1, summary: 'First storage overview.' }],
  },
  {
    path: '/legal/data-retention',
    title: 'Data Retention',
    summary: 'How long each class of data is kept, and what happens after cancellation.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Data',
    history: [{ version: '1.0', date: V1, summary: 'First retention schedule.' }],
    requiresCounsel: true,
  },
  {
    path: '/legal/data-export',
    title: 'Data Export',
    summary: 'How to obtain a copy of your business data.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Data',
    history: [{ version: '1.0', date: V1, summary: 'First export description.' }],
  },
  {
    path: '/legal/data-deletion',
    title: 'Data Deletion',
    summary: 'How to request deletion, what is removed, and what must be retained.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Data',
    history: [{ version: '1.0', date: V1, summary: 'First deletion description.' }],
    requiresCounsel: true,
  },
  {
    path: '/legal/acceptable-use',
    title: 'Acceptable Use',
    summary: 'What you may and may not do with Avenize.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Terms',
    history: [{ version: '1.0', date: V1, summary: 'First acceptable-use policy.' }],
  },
  {
    path: '/legal/refunds',
    title: 'Refunds',
    summary: 'When Avenize refunds a payment and how to request one.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Billing',
    history: [{ version: '1.0', date: V1, summary: 'First refund policy.' }],
    requiresCounsel: true,
  },
  {
    path: '/legal/cancellation',
    title: 'Cancellation',
    summary: 'How to cancel, when access ends and what happens to your data afterwards.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Billing',
    history: [{ version: '1.0', date: V1, summary: 'First cancellation policy.' }],
  },
  {
    path: '/legal/contact',
    title: 'Contact',
    summary: 'How to reach Avenize about privacy, security or billing.',
    version: '1.0',
    effectiveDate: V1,
    updatedDate: V1,
    group: 'Trust',
    history: [{ version: '1.0', date: V1, summary: 'First contact page.' }],
  },
] as const

export function findLegalDocument(path: string): LegalDocument | undefined {
  return LEGAL_DOCUMENTS.find(d => d.path === path)
}

/** Footer shows a curated subset so the marketing footer stays readable. */
export const FOOTER_LEGAL_LINKS: ReadonlyArray<{ to: string; label: string }> = [
  { to: '/legal/privacy', label: 'Privacy' },
  { to: '/legal/terms', label: 'Terms' },
  { to: '/legal/cookies', label: 'Cookies' },
  { to: '/legal/ai-transparency', label: 'AI Transparency' },
  { to: '/legal/security', label: 'Security' },
  { to: '/legal/subprocessors', label: 'Subprocessors' },
  { to: '/legal/data-processing', label: 'Data Processing' },
  { to: '/legal/acceptable-use', label: 'Acceptable Use' },
  { to: '/legal/refunds', label: 'Refunds' },
  { to: '/legal/contact', label: 'Contact' },
]
