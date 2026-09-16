import { AVENIZE_BUSINESS_LIFECYCLES } from './stateMachine'

export const AVENIZE_CAPABILITIES = {
  state: { implementation: 'native', source: 'src/lib/platform/stateMachine.ts' },
  events: { implementation: 'native', source: 'src/lib/platform/businessEvents.ts', store: 'business_events' },
  workflows: { implementation: 'native', source: 'src/lib/platform/workflows.ts', store: 'avenize_workflow_executions' },
  contracts: { implementation: 'native', source: 'src/lib/platform/contracts.ts' },
  idempotency: { implementation: 'native+database', source: 'src/lib/platform/idempotency.ts' },
  observability: { implementation: 'native', source: 'src/lib/platform/observability.ts', store: 'platform_activity_events' },
  aiTelemetry: { implementation: 'native', source: 'src/lib/platform/aiTelemetry.ts', store: 'platform_activity_events' },
  featureFlags: { implementation: 'native', source: 'src/lib/useFeatureFlag.ts', store: 'feature_flags' },
  e2e: { implementation: 'playwright', source: 'tests/e2e' },
  apiMocking: { implementation: 'msw', source: 'tests' },
  errorReporting: { implementation: 'sentry', source: '@sentry/react' },
} as const

export type AvenizeCapability = keyof typeof AVENIZE_CAPABILITIES

export const CAPABILITY_INVARIANTS = [
  'Domain tables remain authoritative; capability layers do not create duplicate transactional records.',
  'business_events is the only tenant business-event bus.',
  'platform_activity_events is the operator telemetry stream and never stores secrets or conversation contents.',
  'Durable workflow uniqueness is delegated to the database idempotency constraint.',
  'Consequential Sarah actions remain server-approved and server-verified.',
  'Production is never the routine test environment; release verification happens before promotion.',
] as const

export const BUSINESS_LIFECYCLE_KEYS = Object.keys(AVENIZE_BUSINESS_LIFECYCLES) as Array<keyof typeof AVENIZE_BUSINESS_LIFECYCLES>
