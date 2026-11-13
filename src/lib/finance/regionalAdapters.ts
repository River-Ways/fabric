/**
 * Jurisdiction adapter registry for Avenize Finance.
 *
 * This registry describes integration readiness; it does not submit invoices,
 * calculate statutory tax, or imply regulatory approval. A jurisdiction becomes
 * production-connected only after its adapter, credentials, contract tests, and
 * any required authority/provider approvals have been verified.
 */

export type RegionalCapability =
  | 'invoice-format'
  | 'tax-reporting'
  | 'e-invoice-submission'
  | 'tax-id-validation'

export type AdapterReadiness =
  | 'planned'
  | 'sandbox'
  | 'production-connected'
  | 'approved'

export interface RegionalAdapterDescriptor {
  /** Stable identifier; do not use a country name as the unique key. */
  id: string
  jurisdiction: string
  name: string
  capabilities: readonly RegionalCapability[]
  readiness: AdapterReadiness
  /** Link to official technical documentation or the standards body. */
  documentationUrl: string
  /** Explicitly state what remains before this can be represented as live. */
  limitations: readonly string[]
}

/**
 * Initial roadmap only. These entries are intentionally non-live until an
 * implementation and its verification evidence are present in the repository.
 */
export const REGIONAL_ADAPTERS: readonly RegionalAdapterDescriptor[] = [
  {
    id: 'ng-nrs-einvoicing',
    jurisdiction: 'NG',
    name: 'Nigeria Revenue Service e-invoicing',
    capabilities: ['invoice-format', 'e-invoice-submission'],
    readiness: 'planned',
    documentationUrl: 'https://www.nrs.gov.ng/',
    limitations: [
      'Deterministic IRN construction and a local UBL-JSON core payload mapper are implemented; neither submits, signs, remotely validates, nor registers invoices.',
      'NRS BusinessID and taxpayer Service ID must be configured from the NRS onboarding process; credentials, complete schema/resource lookups, digital signing, transport, acknowledgements, and sandbox verification remain unimplemented.',
      'Production use requires the applicable NRS/SI/APP onboarding, credentials, technical contract tests, and approval.'
    ],
  },
  {
    id: 'gb-hmrc-vat-mtd',
    jurisdiction: 'GB',
    name: 'HMRC Making Tax Digital for VAT',
    capabilities: ['tax-reporting'],
    readiness: 'planned',
    documentationUrl: 'https://developer.service.hmrc.gov.uk/api-documentation/docs/api/service/vat-api/1.0',
    limitations: [
      'VAT reporting is not the same as an e-invoicing network.',
      'Requires OAuth authorisation, mandatory fraud-prevention headers, sandbox contract tests, and production access.',
    ],
  },
  {
    id: 'eu-en16931-peppol',
    jurisdiction: 'EU',
    name: 'European e-invoice formats and Peppol',
    capabilities: ['invoice-format', 'e-invoice-submission'],
    readiness: 'planned',
    documentationUrl: 'https://peppol.org/',
    limitations: [
      'Requirements vary by country and transaction type.',
      'A format or Peppol implementation alone does not establish country-specific compliance or production access.',
    ],
  },
] as const

export function getRegionalAdapters(jurisdiction?: string): readonly RegionalAdapterDescriptor[] {
  const normalized = jurisdiction?.trim().toUpperCase()
  if (!normalized) return REGIONAL_ADAPTERS
  return REGIONAL_ADAPTERS.filter((adapter) => adapter.jurisdiction === normalized)
}

export function isProductionReady(adapter: RegionalAdapterDescriptor): boolean {
  return adapter.readiness === 'production-connected' || adapter.readiness === 'approved'
}
